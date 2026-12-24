import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:efunda_maps/efunda_maps.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../services/firestore_service.dart';
import '../models/church.dart';
import 'church_detail_screen.dart';
import 'church_detail/map_popup.dart';
import '../theme/app_theme.dart';
import '../models/liturgical_day.dart';
import '../providers/page_diagnostics_provider.dart';
import '../providers/page_header.dart';
import '../widgets/app_logo.dart';
import '../diagnostics/page_registry.dart';
import '../widgets/first_run_tips.dart';
import '../widgets/powered_by_badge.dart';
import '../widgets/quick_nav_icons.dart';
import '../widgets/profile_menu_button.dart';
import '../app.dart';

const _brass = Color(0xFFA9822F);
const _stone = Color(0xFF324054);
const _paperDark = Color(0xFFDDD3BA);
const _cathedralPurple = Color(0xFF6B4C9A);
const _basilicaGold = Color(0xFFB8860B);

IconData _iconForBuildingType(String type) {
  switch (type) {
    case 'Cathedral':
    case 'Basilica':
      return Icons.account_balance; // grand civic-style building, fits a mother church
    case 'Convent':
    case 'Chapel':
      return Icons.home_work; // smaller religious house, distinct from a parish church
    default:
      return Icons.church;
  }
}

Color _colorForBuildingType(String type) {
  switch (type) {
    case 'Cathedral':
      return _cathedralPurple;
    case 'Basilica':
      return _basilicaGold;
    case 'Convent':
    case 'Chapel':
      return _stone;
    default:
      return _brass;
  }
}

class _TimelineItem {
  final DateTime date;
  final String time;
  final String label; // "Mass" | "Communion" | "Sacrament of Reconciliation"
  final String? note;
  final bool isReconciliation;
  final bool isCommunion;
  _TimelineItem({required this.date, required this.time, required this.label, this.note, this.isReconciliation = false, this.isCommunion = false});
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with RouteAware {
  final _mapController = MapController();
  // Real, confirmed bug from the project owner's own Logs page - by far
  // the single most common entry there (75 of 200), 2026-12-14:
  // "Exception: You need to have the FlutterMap widget rendered at least
  // once before using the MapController." Root cause: `FlutterMap` itself
  // only gets built once `_churches` has loaded (see its `initialCenter`
  // below, which reads `_churches!.first`) - so on a fresh load, it isn't
  // in the widget tree at all yet. `_useMyLocation()` (below) is kicked
  // off from `initState` at the same time as `_load()`, and calls
  // `_mapController.move(...)` the moment a position comes back - for
  // anyone who already granted location permission (a cached GPS fix
  // can resolve in a handful of milliseconds), that chain of awaits can
  // easily finish before the Firestore church fetch does, so the map
  // controller gets used before `FlutterMap` has ever rendered. Fixed
  // with `onMapReady` (flutter_map's own callback for exactly this) -
  // see `_mapReady`/`_pendingMove` below and the `MapOptions` in `build`.
  bool _mapReady = false;
  (LatLng, double)? _pendingMove;
  List<Church>? _churches;
  Map<String, List<ServiceEntry>> _upcoming = {};
  Map<String, List<ConfessionTime>> _confessions = {};
  Object? _error;
  Position? _userPosition;
  String? _selectedChurchId;
  String _statusMessage = '';
  bool _mapVisible = true;
  // null = still checking/asking; true = granted (hide the "Use my
  // location" button, nothing left to ask); false = denied (hide "Hide
  // map"/"Can I make it?" - both need a real position to mean anything,
  // so there's nothing useful behind them until permission is granted).
  // The project owner's own ask: "When the site or app loads, the user
  // is asked to use their location, if they agree, no need to show use
  // location, only hide map and can I make it, if rejected, don't show
  // the map and can I make up, only use my location."
  bool? _locationGranted;

  // First-run coach-mark targets - see first_run_tips.dart. Map is the
  // very first real screen anyone lands on after onboarding, so it's
  // the natural place to introduce these three buttons once.
  final _useLocationKey = GlobalKey();
  final _hideMapKey = GlobalKey();
  final _canIMakeItKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
    // Tips used to be scheduled on the very first frame, before
    // _useMyLocation()'s permission check had a chance to come back -
    // that race is exactly what the project owner caught in a screenshot:
    // the "Use my location" message showing while the highlight box had
    // already jumped to wherever "Hide map"/"Can I make it" ended up once
    // that button disappeared. Waiting for _useMyLocation() to actually
    // settle first, then picking steps from the same _locationGranted
    // value the build method itself uses, guarantees the tour only ever
    // points at buttons that are genuinely on screen at that moment - the
    // project owner's own words: "the information box should show for
    // buttons that are visible not for hidden ones."
    _useMyLocation().then((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showMapTips();
      });
    });
    // 2026-12-14: pulled from lib/diagnostics/page_registry.dart - this
    // used to be its own separate copy of the same two checks
    // home_screen.dart's _syncDiagnosticsForTab also ran, so a change to
    // one could silently drift from the other. Still registered here too
    // (not just from home_screen.dart) because this screen is also
    // reachable without ever going through HomeShell's own tab-switch
    // logic - straight to /map on page load.
    registerPageDiagnostics('Map', mapDiagnostics());
  }

  void _showMapTips() {
    // Same conditions the Wrap below actually uses to decide what's on
    // screen - never a step for a button this run of the tour won't show.
    final steps = [
      if (_locationGranted != true)
        TipStep(
          targetKey: _useLocationKey,
          title: 'Use my location',
          message: 'Tap this once and the app shows real distance and travel time from wherever you are - the other two buttons only do anything useful once this is allowed.',
        ),
      if (_locationGranted != false) ...[
        TipStep(
          targetKey: _hideMapKey,
          title: 'Hide map',
          message: 'Hides the map itself if you just want the list of churches and times - tap again any time to bring it back.',
        ),
        TipStep(
          targetKey: _canIMakeItKey,
          title: 'Can I make it?',
          message: "Checks every church's upcoming Mass against how long it'd take you to get there right now, so you know which ones you can still reach today.",
        ),
      ],
    ];
    if (steps.isEmpty) return;
    showFirstRunTips(context, prefsKey: 'tips_map_v1', steps: steps);
  }

  // Same reasoning, same pattern as hymns_screen.dart/readings_screen.dart:
  // without this, Mass times added/edited in the Admin Panel (a separate
  // pushed screen) never show up back here until the whole app reloads,
  // since _load() above only ever ran once, in initState - the project
  // owner's own bug report: "I added the mass and still see 'No upcoming
  // service'." Re-running _load() the instant you're navigated back to
  // this tab fixes that automatically, no manual refresh needed.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) rootRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() => _load();

  Future<void> _load() async {
    try {
      final service = FirestoreService();
      final allChurches = await service.getAllChurches();
      // (0,0) is the explicit "GPS not set yet" sentinel - filtered here,
      // once, at the source, rather than needing every downstream usage
      // (pin plotting, directions links, distance sorting) to each
      // separately guard against it. isActive:false (an admin still
      // confirming the church in person) is filtered the same way.
      final gpsFiltered = allChurches.where((c) => c.isActive && !(c.geopoint.latitude == 0 && c.geopoint.longitude == 0)).toList();
      final upcomingResults = await Future.wait(
        gpsFiltered.map((c) async {
          final upcoming = await service.getUpcomingServicesWithTemplates(c.parishId, c.id, daysAhead: 7);
          return MapEntry(c.id, upcoming);
        }),
      );
      final upcomingByChurch = Map.fromEntries(upcomingResults);
      // A venue (school hall, community hall) only belongs on the main
      // map while it actually has a Mass coming up - a permanent church
      // always shows regardless. Reuses the upcoming-services fetch just
      // above rather than querying again to check the same thing twice.
      final churches = gpsFiltered.where((c) => c.venueType != 'venue' || (upcomingByChurch[c.id]?.isNotEmpty ?? false)).toList();
      final confessionResults = await Future.wait(
        churches.map((c) async {
          final times = await service.getConfessionTimes(c.parishId, c.id);
          return MapEntry(c.id, times);
        }),
      );
      setState(() {
        _churches = churches;
        _upcoming = {for (final c in churches) c.id: upcomingByChurch[c.id] ?? []};
        _confessions = Map.fromEntries(confessionResults);
      });
    } catch (e) {
      setState(() => _error = e);
    }
  }

  Church? get _selectedChurch =>
      _selectedChurchId == null ? null : _churches?.firstWhere((c) => c.id == _selectedChurchId);

  ServiceEntry? _nextFor(String churchId) {
    final list = _upcoming[churchId];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  String _dayLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final serviceDay = DateTime(date.year, date.month, date.day);
    final diff = serviceDay.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][date.weekday - 1];
  }

  String _formatNext(ServiceEntry s) {
    final typeLabel = s.type == 'CommunionService' ? 'Communion Service' : 'Mass';
    return '${_dayLabel(s.date)} ${s.time} — $typeLabel';
  }

  int _weekdayIndex(String name) {
    const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return names.indexOf(name) + 1; // matches DateTime.weekday (Mon=1..Sun=7)
  }

  /// One merged, chronologically sorted list of everything happening this
  /// week at a church - Mass, Communion Service, and Reconciliation all
  /// together, tagged distinctly, since that's how someone actually plans
  /// their week around it rather than checking two separate lists.
  List<_TimelineItem> _timelineFor(String churchId) {
    final items = <_TimelineItem>[];

    for (final s in _upcoming[churchId] ?? []) {
      final isCommunion = s.type == 'CommunionService';
      items.add(_TimelineItem(
        date: s.date, time: s.time,
        label: isCommunion ? 'Communion' : 'Mass',
        note: s.notes, isCommunion: isCommunion,
      ));
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final c in _confessions[churchId] ?? []) {
      final targetWeekday = _weekdayIndex(c.dayOfWeek);
      for (int offset = 0; offset < 7; offset++) {
        final d = today.add(Duration(days: offset));
        if (d.weekday == targetWeekday) {
          items.add(_TimelineItem(
            date: d, time: c.startTime,
            label: 'Sacrament of Reconciliation',
            note: c.endTime != null ? 'Until ${c.endTime}' : c.notes,
            isReconciliation: true,
          ));
          break;
        }
      }
    }

    items.sort((a, b) {
      final dateCompare = a.date.compareTo(b.date);
      return dateCompare != 0 ? dateCompare : a.time.compareTo(b.time);
    });
    return items;
  }

  void _zoomIn() {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + 1);
  }

  void _zoomOut() {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom - 1);
  }

  double? _distanceKm(Church c) {
    if (_userPosition == null) return null;
    return Geolocator.distanceBetween(
          _userPosition!.latitude, _userPosition!.longitude,
          c.geopoint.latitude, c.geopoint.longitude,
        ) /
        1000;
  }

  List<Church> get _sortedChurches {
    if (_churches == null) return [];
    final list = [..._churches!];
    if (_userPosition != null) {
      list.sort((a, b) => _distanceKm(a)!.compareTo(_distanceKm(b)!));
    }
    return list;
  }

  List<LatLng>? _routePoints;
  List<Map<String, dynamic>>? _feasibleMasses; // null = not checked yet
  List<Map<String, dynamic>>? _tomorrowFallback; // only populated if today has nothing feasible
  bool _checkingFeasibility = false;
  Timer? _feasibilityHideTimer;

  bool _showMapHiddenMessage = false;
  Timer? _mapMessageHideTimer;

  // The project owner's own ask: "if the user didn't accept the location,
  // there is no need to show the map at the bottom." _mapVisible alone
  // used to control this, but that only tracks the manual "Hide map"
  // toggle - which is itself hidden once permission is denied, so nothing
  // could ever turn this back off for that case. Folding the permission
  // state into the same check means a denial hides the map section
  // outright, with no separate toggle needed.
  bool get _mapSectionVisible => _mapVisible && _locationGranted != false;

  @override
  void dispose() {
    rootRouteObserver.unsubscribe(this);
    _feasibilityHideTimer?.cancel();
    _mapMessageHideTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkCanIStillMakeIt() async {
    if (_userPosition == null) {
      await _useMyLocation();
      if (_userPosition == null) return; // permission denied or location unavailable
    }
    setState(() { _checkingFeasibility = true; _feasibleMasses = null; _tomorrowFallback = null; });

    final service = FirestoreService();
    final now = DateTime.now();
    final userPoint = LatLng(_userPosition!.latitude, _userPosition!.longitude);
    final candidates = <Map<String, dynamic>>[];

    await Future.wait((_churches ?? []).map((c) async {
      final services = await service.getUpcomingServicesWithTemplates(c.parishId, c.id, daysAhead: 1, hidePast: true);
      if (services.isEmpty) return;
      final next = services.first;
      // Only consider it if it's genuinely today, not spilling into tomorrow.
      if (!DateUtils.isSameDay(next.date, now)) return;

      final churchPoint = LatLng(c.geopoint.latitude, c.geopoint.longitude);
      final route = await service.getRouteWithDuration(userPoint, churchPoint);
      final bool isEstimate = route == null;
      final travelMinutes = route != null
          ? route['durationMinutes']!
          : (Geolocator.distanceBetween(userPoint.latitude, userPoint.longitude, churchPoint.latitude, churchPoint.longitude) / 1000) / 40 * 60; // rough fallback: ~40km/h average

      final bufferMinutes = next.dateTime.difference(now).inMinutes - travelMinutes.round();
      if (bufferMinutes >= 5) { // need at least 5 minutes to spare, not a photo finish
        candidates.add({
          'church': c,
          'service': next,
          'travelMinutes': travelMinutes.round(),
          'isEstimate': isEstimate,
        });
      }
    }));

    candidates.sort((a, b) => (a['service'] as ServiceEntry).dateTime.compareTo((b['service'] as ServiceEntry).dateTime));

    // Nothing left to reach today - rather than a dead-end "no", show
    // tomorrow's earliest options too, purely informational (no travel-time
    // feasibility check needed since there's no urgency yet).
    List<Map<String, dynamic>>? tomorrow;
    if (candidates.isEmpty) {
      final tomorrowCandidates = <Map<String, dynamic>>[];
      final tomorrowDate = now.add(const Duration(days: 1));
      await Future.wait((_churches ?? []).map((c) async {
        final services = await service.getUpcomingServicesWithTemplates(c.parishId, c.id, daysAhead: 2, hidePast: true);
        final tomorrowService = services.where((s) => DateUtils.isSameDay(s.date, tomorrowDate)).toList();
        if (tomorrowService.isNotEmpty) {
          tomorrowCandidates.add({'church': c, 'service': tomorrowService.first});
        }
      }));
      tomorrowCandidates.sort((a, b) => (a['service'] as ServiceEntry).dateTime.compareTo((b['service'] as ServiceEntry).dateTime));
      tomorrow = tomorrowCandidates;
    }

    if (mounted) {
      setState(() { _feasibleMasses = candidates; _tomorrowFallback = tomorrow; _checkingFeasibility = false; });
      _feasibilityHideTimer?.cancel();
      _feasibilityHideTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() { _feasibleMasses = null; _tomorrowFallback = null; });
      });
    }
  }

  Future<void> _refreshRoute() async {
    if (_userPosition == null || _selectedChurchId == null) {
      if (_routePoints != null) setState(() => _routePoints = null);
      return;
    }
    final church = _churches?.firstWhere((c) => c.id == _selectedChurchId);
    if (church == null) return;
    final route = await FirestoreService().getRoute(
      LatLng(_userPosition!.latitude, _userPosition!.longitude),
      LatLng(church.geopoint.latitude, church.geopoint.longitude),
    );
    if (mounted) setState(() => _routePoints = route);
  }

  // Routes every camera move through the same readiness check, not just
  // the one call site (`_useMyLocation`, below) actually proven to race.
  // The other callers (`_showAll`, `_selectChurch`) only ever run from a
  // button tap, so by the time they fire the map has essentially always
  // rendered - but guarding them too costs nothing and means no future
  // caller can reintroduce this same exception by accident. A move
  // requested before the map is ready is remembered and replayed the
  // moment `onMapReady` fires (see `MapOptions` in `build`), rather than
  // just silently dropped - so `_useMyLocation()` finishing first still
  // ends up centred on the right spot once the map actually appears.
  void _safeMove(LatLng point, double zoom) {
    if (_mapReady) {
      _mapController.move(point, zoom);
    } else {
      _pendingMove = (point, zoom);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _statusMessage = 'Locating…');
    if (!await Geolocator.isLocationServiceEnabled()) {
      // Services off at the OS level isn't the same thing as the app's
      // own permission being denied - leave _locationGranted as-is (most
      // likely still null on the very first load) rather than hiding the
      // "Use my location" button for a state it can't actually fix by
      // itself; tapping it again is still the right next step once the
      // person turns location services back on.
      setState(() => _statusMessage = 'Location services are off on this device.');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      setState(() {
        _statusMessage = 'Location permission denied — showing all churches without distance.';
        _locationGranted = false;
      });
      return;
    }
    final pos = await Geolocator.getCurrentPosition();
    setState(() {
      _userPosition = pos;
      _statusMessage = 'Showing distance from your location.';
      _locationGranted = true;
    });
    _safeMove(LatLng(pos.latitude, pos.longitude), 10);
    await _refreshRoute();
  }

  void _showAll() {
    if (_churches == null || _churches!.isEmpty) return;
    final points = _churches!.map((c) => LatLng(c.geopoint.latitude, c.geopoint.longitude)).toList();
    if (_userPosition != null) points.add(LatLng(_userPosition!.latitude, _userPosition!.longitude));
    setState(() { _selectedChurchId = null; _routePoints = null; });
    // Confirmed real crash: "Unsupported operation: Infinity or NaN
    // toInt." CameraFit.bounds works out a zoom level by dividing by the
    // bounds' own width/height - a bounds built from a single point (or
    // several points that all land on the exact same spot) has zero
    // span, so that division produces Infinity/NaN and flutter_map
    // crashes trying to round it to a zoom level. Hit this exactly:
    // tapping "Show all" with only one church on the map and no user
    // location yet. A single point has nothing to "fit" anyway - just
    // centre on it at a sensible zoom instead of asking flutter_map to
    // fit a zero-area box.
    if (points.length == 1) {
      _safeMove(points.first, 14);
      return;
    }
    final bounds = LatLngBounds.fromPoints(points);
    if (bounds.north == bounds.south && bounds.east == bounds.west) {
      _safeMove(points.first, 14);
      return;
    }
    // Only the single-point/zero-span cases above go through _safeMove's
    // pending-replay (they're also the only ones the real crash this
    // round was found from, "Show all" with one church) - this one stays
    // a direct, _mapReady-guarded call: it's always from a button tap,
    // so the map is effectively always ready, and CameraFit.bounds has
    // no simple (point, zoom) shape to queue the same way.
    if (_mapReady) {
      _mapController.fitCamera(CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(48),
      ));
    }
  }

  void _selectChurch(Church c) {
    setState(() => _selectedChurchId = _selectedChurchId == c.id ? null : c.id);
    if (_selectedChurchId == c.id) {
      _safeMove(LatLng(c.geopoint.latitude, c.geopoint.longitude), 12);
      _refreshRoute();
    } else {
      setState(() => _routePoints = null);
    }
  }

  // Project owner's own ask (2026-12-06): "when I click get directions, I
  // get out of the app, I need to be in the app to do everything, is
  // that possible?" This screen already draws a real road-following
  // route on its own embedded map the moment a selected church has both
  // a user location and a church pin (_refreshRoute, called from
  // _selectChurch/_useMyLocation above) - "Get Directions" used to skip
  // straight past all of that and launch Google/Apple Maps externally
  // instead. Replaced the old zoom-only `_showRouteFor` (project owner's
  // report, 2026-12-12: "the buttons are not showing the same results" -
  // this screen's own church list already opens MapPopupDialog for its
  // "Get Directions" button, same as church_detail_screen.dart, but this
  // top card's button was still its own separate, older zoom-the-map-only
  // behaviour, with none of MapPopupDialog's distance/time/Drive-Walk-
  // Cycle/Navigate - two different-looking, different-behaving "Get
  // Directions" buttons on the very same screen). Now both buttons on
  // this screen open the exact same dialog.
  void _showRouteFor(Church c) => showDialog(context: context, builder: (_) => MapPopupDialog(church: c));

  @override
  Widget build(BuildContext context) {
    // 2026-12-23, project owner's own ask ("I want the top nav like the
    // bottom nav, content inside... full window width") - registered with
    // HomeShell instead of rendered as this body's own first child, so it
    // can be shown full width, above the Help/Chat rails, instead of
    // squeezed into the same narrow middle column as the rest of this
    // page. Every build re-registers (not just initState) since this
    // reads live fields (_locationGranted, _mapVisible, _checkingFeasibility)
    // that change via setState on this same screen - see
    // page_header.dart's own doc comment for the full reasoning.
    final header = Container(
      width: double.infinity,
      color: _stone,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Brand kicker, centered across the full header width - same
          // widget/placement as AppPageHeader's own (2026-12-23, project
          // owner: "I like this the app name on top... please put it on
          // other pages so I can see how it looks").
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Center(
              child: AppLogo(horizontal: true, iconSize: 12, fontSize: 10, iconColor: Colors.white70, textColor: Colors.white70),
            ),
          ),
          // 2026-12-20, project owner's own ask (item 7 of the big
          // list): "I need Map to have the same icons as the one
          // we have on other pages... I do not want the app to
          // look like pages patched together." Map was the one
          // screen not yet embedding QuickNavIcons/ProfileMenuButton
          // in its own header, the shared row Browse/Readings/
          // Hymns already had - this brings it in line with those.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Font/size matched to AppPageHeader (2026-12-20,
                    // project owner's own ask: "Use the same format as the
                    // one in Map, the font and the size, on every page") -
                    // Map was actually the one page NOT matching that shared
                    // style (plain sans-serif 17px here vs. appSerif 22px
                    // everywhere else), so this brings Map in line with the
                    // standard rather than the other way around; the title+
                    // description PATTERN itself (this is what the project
                    // owner pointed at as the example to copy) is unchanged.
                    const Text('Find a Church', style: TextStyle(color: Colors.white, fontSize: 22, fontFamily: appSerif)),
                    const SizedBox(height: 2),
                    Text('Real coordinates, live distance from wherever you are.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                  ],
                ),
              ),
              const QuickNavIcons(),
              const ProfileMenuButton(embedded: true),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Granted: nothing left to ask, so this button just
              // isn't shown. Denied: this is the only button shown
              // at all, so there's always a way to retry/grant
              // later. Still-checking (null, the instant right
              // after this screen opens): shown by default so the
              // row isn't empty for that first flash of a frame.
              if (_locationGranted != true)
                FilledButton.icon(
                  key: _useLocationKey,
                  style: FilledButton.styleFrom(backgroundColor: _brass, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                  onPressed: _useMyLocation,
                  icon: const Icon(Icons.my_location, size: 15),
                  label: const Text('Use my location', style: TextStyle(fontSize: 12)),
                ),
              if (_locationGranted != false) ...[
                if (_mapVisible && _selectedChurchId != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                    onPressed: _showAll,
                    icon: const Icon(Icons.zoom_out_map, size: 15),
                    label: const Text('Show all', style: TextStyle(fontSize: 12)),
                  ),
                OutlinedButton.icon(
                  key: _hideMapKey,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                  onPressed: () {
                    setState(() => _mapVisible = !_mapVisible);
                    _mapMessageHideTimer?.cancel();
                    if (!_mapVisible) {
                      setState(() => _showMapHiddenMessage = true);
                      _mapMessageHideTimer = Timer(const Duration(seconds: 10), () {
                        if (mounted) setState(() => _showMapHiddenMessage = false);
                      });
                    }
                  },
                  icon: Icon(_mapVisible ? Icons.map_outlined : Icons.map, size: 15),
                  label: Text(_mapVisible ? 'Hide map' : 'Show map', style: const TextStyle(fontSize: 12)),
                ),
                OutlinedButton.icon(
                  key: _canIMakeItKey,
                  style: OutlinedButton.styleFrom(foregroundColor: _brass, side: const BorderSide(color: _brass, width: 1.5), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                  onPressed: _checkingFeasibility ? null : _checkCanIStillMakeIt,
                  icon: _checkingFeasibility
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _brass))
                      : const Icon(Icons.access_time_filled, size: 15),
                  label: const Text('Can I make it?', style: TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Registers `header` with HomeShell only while Map (tab index
            // 0) is the active tab - see PageHeaderRegistrar's own doc
            // comment in page_header.dart for why a plain one-shot
            // registerPageHeader call from build() isn't enough here.
            PageHeaderRegistrar(tabIndex: 0, header: header),
            const _DailyVerseCard(),

            if (_feasibleMasses != null)
              Container(
                width: double.infinity,
                color: _feasibleMasses!.isEmpty
                    ? ((_tomorrowFallback?.isNotEmpty ?? false) ? Colors.amber.shade50 : Colors.red.shade50)
                    : Colors.green.shade50,
                padding: const EdgeInsets.all(14),
                child: _feasibleMasses!.isEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Nothing left you can reach today.",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          if (_tomorrowFallback != null && _tomorrowFallback!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Text("Tomorrow's earliest:", style: TextStyle(fontSize: 12, color: Colors.black54)),
                            const SizedBox(height: 6),
                            ..._tomorrowFallback!.take(3).map((f) {
                              final c = f['church'] as Church;
                              final s = f['service'] as ServiceEntry;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: RichText(
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 13, color: Colors.black87),
                                    children: [
                                      TextSpan(text: '${c.name} ', style: const TextStyle(fontWeight: FontWeight.bold)),
                                      TextSpan(text: '— ${s.time} ${s.type == 'CommunionService' ? 'Communion Service' : 'Mass'}'),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ] else
                            const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text("Nothing published for tomorrow yet either — check back closer to the day.",
                                  style: TextStyle(fontSize: 12, color: Colors.black54)),
                            ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('You can still make it to ${_feasibleMasses!.length} church${_feasibleMasses!.length > 1 ? 'es' : ''} today:',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 8),
                          ..._feasibleMasses!.take(3).map((f) {
                            final c = f['church'] as Church;
                            final s = f['service'] as ServiceEntry;
                            final travelMin = f['travelMinutes'] as int;
                            final isEstimate = f['isEstimate'] as bool;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: RichText(
                                      text: TextSpan(
                                        style: const TextStyle(fontSize: 13, color: Colors.black87),
                                        children: [
                                          TextSpan(text: '${c.name} ', style: const TextStyle(fontWeight: FontWeight.bold)),
                                          TextSpan(text: '— ${s.time} ${s.type == 'CommunionService' ? 'Communion Service' : 'Mass'}, '
                                              '~$travelMin min away${isEstimate ? ' (estimated)' : ''}'),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    // In-app directions dialog instead of
                                    // launching an external maps app - see
                                    // MapPopupDialog's own doc comment.
                                    icon: const Icon(Icons.directions, size: 18, color: _brass),
                                    onPressed: () => showDialog(context: context, builder: (_) => MapPopupDialog(church: c)),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
              ),

            if (_error != null)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('Could not load churches:\n$_error', textAlign: TextAlign.center),
                  ),
                ),
              )
            else if (_churches == null)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else ...[
              if (_mapSectionVisible)
                SizedBox(
                  height: 320,
                  child: Stack(
                    children: [
                      FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _churches!.isNotEmpty
                            ? LatLng(_churches!.first.geopoint.latitude, _churches!.first.geopoint.longitude)
                            : const LatLng(-30.5595, 22.9375),
                        initialZoom: 10,
                        onTap: (_, __) => setState(() { _selectedChurchId = null; _routePoints = null; }),
                        // flutter_map's own signal that the MapController is
                        // now actually safe to use - see the long comment on
                        // `_mapReady` above for why this was missing and what
                        // it broke. Replays whatever `_safeMove` queued (most
                        // commonly `_useMyLocation()` finishing before this
                        // widget had rendered at all) the instant it's safe.
                        onMapReady: () {
                          _mapReady = true;
                          final pending = _pendingMove;
                          if (pending != null) {
                            _pendingMove = null;
                            _mapController.move(pending.$1, pending.$2);
                          }
                        },
                      ),
                      children: [
                        const GeoTileLayer(),
                        const GeoAttribution(),
                        if (_routePoints != null)
                          PolylineLayer(polylines: [
                            Polyline(points: _routePoints!, strokeWidth: 4, color: _stone),
                          ]),
                        MarkerLayer(
                          markers: [
                            if (_userPosition != null)
                              Marker(
                                point: LatLng(_userPosition!.latitude, _userPosition!.longitude),
                                width: 20, height: 20,
                                child: Container(
                                  decoration: BoxDecoration(color: _stone, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                                ),
                              ),
                            ..._churches!.map((c) => Marker(
                                  point: LatLng(c.geopoint.latitude, c.geopoint.longitude),
                                  width: 40, height: 40,
                                  child: GestureDetector(
                                    onTap: () => _selectChurch(c),
                                    child: Icon(_iconForBuildingType(c.buildingType),
                                        color: _selectedChurchId == c.id ? _stone : _colorForBuildingType(c.buildingType),
                                        size: 34),
                                  ),
                                )),
                          ],
                        ),
                      ],
                    ),

                    Positioned(
                      top: 12, left: 12,
                      child: Column(
                        children: [
                          Material(
                            elevation: 3,
                            borderRadius: BorderRadius.circular(4),
                            child: InkWell(
                              onTap: _zoomIn,
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                width: 34, height: 34,
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                                child: const Icon(Icons.add, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Material(
                            elevation: 3,
                            borderRadius: BorderRadius.circular(4),
                            child: InkWell(
                              onTap: _zoomOut,
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                width: 34, height: 34,
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                                child: const Icon(Icons.remove, size: 18),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_selectedChurch != null)
                      // Deliberately compact - the project owner reported this
                      // card (previously padded(12), with its own full-size
                      // name/address/time rows and a tall full-width button)
                      // was eating too much of the small 320px map, leaving
                      // barely any actual map/location visible underneath it.
                      // Everything below is the same information, just tighter:
                      // smaller padding, single-line address (was unbounded -
                      // a long address could wrap to 2 lines and grow the
                      // card unpredictably), less space between rows, and a
                      // shorter button.
                      Positioned(
                        top: 8, left: 8, right: 8,
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(_iconForBuildingType(_selectedChurch!.buildingType),
                                        color: _colorForBuildingType(_selectedChurch!.buildingType), size: 16),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(_selectedChurch!.name,
                                          maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close, size: 15),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () => setState(() { _selectedChurchId = null; _routePoints = null; }),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    const Icon(Icons.location_on, size: 12, color: Colors.black54),
                                    const SizedBox(width: 4),
                                    Expanded(child: Text(_selectedChurch!.address,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10, color: Colors.black54))),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    const Icon(Icons.access_time, size: 12, color: Colors.black87),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        _nextFor(_selectedChurch!.id) != null
                                            ? _formatNext(_nextFor(_selectedChurch!.id)!)
                                            : 'No upcoming service listed',
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                SizedBox(
                                  width: double.infinity,
                                  height: 28,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(backgroundColor: _brass, padding: const EdgeInsets.symmetric(vertical: 4)),
                                    onPressed: () => _showRouteFor(_selectedChurch!),
                                    icon: const Icon(Icons.directions, size: 13),
                                    label: const Text('Get Directions', style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // 2026-12-14, the project owner's own ask: "It is
                    // Powered by eFundaSA, even on the map." Bottom-left
                    // so it doesn't collide with GeoAttribution's own
                    // usual bottom-right tile-source credit.
                    const Positioned(
                      bottom: 6, left: 6,
                      child: PoweredByBadge(light: true),
                    ),
                  ],
                ),
              )
              else if (_showMapHiddenMessage && _locationGranted != false)
                Container(
                  width: double.infinity,
                  color: _paperDark,
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                  child: const Row(
                    children: [
                      Icon(Icons.map_outlined, color: Colors.black38, size: 14),
                      SizedBox(width: 6),
                      Text('Map hidden to save data', style: TextStyle(color: Colors.black45, fontSize: 11)),
                    ],
                  ),
                ),

              if (_statusMessage.isNotEmpty)
                Container(
                  width: double.infinity,
                  color: _paperDark,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(_statusMessage, style: const TextStyle(fontSize: 12)),
                ),

              Expanded(
                child: CenteredContent(
                  child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _sortedChurches.length,
                  itemBuilder: (context, i) {
                    final c = _sortedChurches[i];
                    final dist = _distanceKm(c);
                    final isOpen = _selectedChurchId == c.id;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          ListTile(
                            leading: Icon(_iconForBuildingType(c.buildingType), color: _colorForBuildingType(c.buildingType)),
                            title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Row(
                              children: [
                                const Icon(Icons.location_on, size: 12, color: Colors.black45),
                                const SizedBox(width: 3),
                                Expanded(child: Text(c.address, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                            trailing: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (dist != null)
                                  Text('${dist.toStringAsFixed(1)} km',
                                      style: const TextStyle(color: _brass, fontWeight: FontWeight.bold, fontSize: 12)),
                                if (_nextFor(c.id) != null) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _nextFor(c.id)!.type == 'CommunionService' ? null : Colors.green.shade100,
                                      border: _nextFor(c.id)!.type == 'CommunionService' ? Border.all(color: Colors.black26) : null,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(_formatNext(_nextFor(c.id)!), style: const TextStyle(fontSize: 10)),
                                  ),
                                ] else
                                  const Text('No upcoming service', style: TextStyle(fontSize: 10, color: Colors.black45)),
                              ],
                            ),
                            onTap: () => _selectChurch(c),
                          ),

                          if (isOpen)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.event_note, size: 13, color: _stone),
                                      SizedBox(width: 4),
                                      Text('This week', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  if (_timelineFor(c.id).isEmpty)
                                    const Text('Nothing listed yet', style: TextStyle(fontSize: 11, color: Colors.black45))
                                  else
                                    ..._timelineFor(c.id).map((item) {
                                      final tagColor = item.isReconciliation
                                          ? Colors.blue.shade50
                                          : (item.isCommunion ? null : Colors.green.shade100);
                                      final hasBorder = item.isReconciliation || item.isCommunion;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 3),
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            SizedBox(width: 46, child: Text(item.time, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
                                            SizedBox(width: 46, child: Text(_dayLabel(item.date), style: const TextStyle(fontSize: 11, color: Colors.black54))),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: tagColor,
                                                border: hasBorder ? Border.all(color: Colors.black26) : null,
                                                borderRadius: BorderRadius.circular(3),
                                              ),
                                              child: Text(item.label, style: const TextStyle(fontSize: 10)),
                                            ),
                                            if (item.note != null) ...[
                                              const SizedBox(width: 6),
                                              Expanded(child: Text(item.note!, style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.black54))),
                                            ],
                                          ],
                                        ),
                                      );
                                    }),

                                  // Only shown as its own header+icon section when there's
                                  // genuinely nothing to merge into the week list above.
                                  if ((_confessions[c.id] ?? []).isEmpty) ...[
                                    const SizedBox(height: 12),
                                    const Row(
                                      children: [
                                        Icon(Icons.watch_later_outlined, size: 13, color: _stone),
                                        SizedBox(width: 4),
                                        Text('Sacrament of Reconciliation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    const Text('Contact the parish office', style: TextStyle(fontSize: 11, color: Colors.black45)),
                                  ],
                                ],
                              ),
                            ),

                          if (isOpen)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => showDialog(context: context, builder: (_) => MapPopupDialog(church: c)),
                                      icon: const Icon(Icons.directions, size: 16),
                                      label: const Text('Get Directions'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: _stone),
                                      // backTo (2026-12-23, "Back button only
                                      // takes me to map" report) - this one
                                      // really is reached from Map, so Map
                                      // is the correct fallback here; now
                                      // explicit rather than incidental.
                                      onPressed: () => ChurchDetailScreen.open(context, parishId: c.parishId, churchId: c.id, backLabel: 'Map', backTo: '/map'),
                                      child: const Text('More Info'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Reuses the verseForTheDay field already on today's LiturgicalDay -
/// no new content pipeline needed, just surfacing what an admin already
/// fills in as part of the daily reading, somewhere more visible than
/// only inside the full Readings screen. Shows nothing at all if today
/// has no verse set, rather than an empty or placeholder card.
class _DailyVerseCard extends StatelessWidget {
  const _DailyVerseCard();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LiturgicalDay?>(
      future: FirestoreService().getLiturgicalDay(DateTime.now()),
      builder: (context, snap) {
        final verse = snap.data?.readingsByLanguage['en']?.verseForTheDay;
        if (verse == null || verse.isEmpty) return const SizedBox.shrink();
        final citation = snap.data?.readingsByLanguage['en']?.verseForTheDayCitation;
        return InkWell(
          // Real URL (2026-12-20, project owner's own ask: "every page
          // must have a url"). Bonus, found while fixing this: `citation`
          // (computed just above, already shown in the text below) was
          // never actually passed anywhere - tapping this always opened
          // Bible's default view, not the actual verse for the day shown
          // on screen. Fixed as part of the same change, free.
          onTap: () => context.push(citation != null && citation.isNotEmpty
              ? '/bible?citation=${Uri.encodeComponent(citation)}'
              : '/bible'),
          child: Container(
            width: double.infinity,
            color: AppColors.paperDark,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.menu_book_outlined, size: 16, color: AppColors.brass),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      style: const TextStyle(fontSize: 12, color: Colors.black87, fontStyle: FontStyle.italic),
                      children: [
                        TextSpan(text: '"$verse"'),
                        if (citation != null && citation.isNotEmpty) TextSpan(text: '  — $citation', style: const TextStyle(fontStyle: FontStyle.normal, color: Colors.black54)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}