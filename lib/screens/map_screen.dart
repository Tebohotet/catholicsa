import 'dart:async';
import 'dart:ui';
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
import '../providers/page_help_menu.dart';
import '../widgets/app_logo.dart';
import '../widgets/page_help_content.dart';
import '../diagnostics/page_registry.dart';
import '../widgets/first_run_tips.dart';
import '../widgets/powered_by_badge.dart';
import '../widgets/profile_menu_button.dart';
import '../app.dart';

const _brass = Color(0xFFA9822F);
const _stone = Color(0xFF324054);
const _paperDark = Color(0xFFDDD3BA);
const _cathedralPurple = Color(0xFF6B4C9A);
const _basilicaGold = Color(0xFFB8860B);

/// 2026-12-25, project owner's own ask: the Help rail shouldn't show while
/// the actual map is on screen - there's no spare room for it there, and
/// nothing in it that the map's own floating buttons ("Use my location",
/// "Can I make it?") don't already cover. Only once "Hide map"/the list
/// view toggle switches to plain text - where there's real space for it -
/// should it appear. A plain top-level ValueNotifier, same pattern as
/// activeTabIndex/fullScreenRailsHiddenForTab (page_header.dart) -
/// HomeShell (home_screen.dart) reads this directly since it has no access
/// to Map's own State. Mirrors `_mapVisible` below exactly; kept in sync at
/// both of this screen's own toggle sites.
final mapIsShowingMapNotifier = ValueNotifier<bool>(true);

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

  // 2026-12-25, project owner's own ask ("I want my map page to look
  // like [Google Maps]... just our style") - the floating search bar
  // over the full map now genuinely filters, rather than sitting there
  // just for looks. Shared between map mode (floating bar) and list mode
  // (plain inline field) - see _searchField below - so switching between
  // them never loses what you typed.
  final _searchController = TextEditingController();
  String _searchQuery = '';

  // First-run coach-mark targets - see first_run_tips.dart. Map is the
  // very first real screen anyone lands on after onboarding, so it's
  // the natural place to introduce these three buttons once. Still the
  // same three targets after the 2026-12-25 redesign below - "Use my
  // location" and "Can I make it?" now live in the floating chip row
  // over the map instead of a solid header Wrap, and "Hide map" is now
  // its own floating round button instead of a third chip, but a
  // GlobalKey points at wherever its own widget actually renders, so
  // the tour needs no changes at all.
  final _useLocationKey = GlobalKey();
  final _hideMapKey = GlobalKey();
  final _canIMakeItKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(() {
      final q = _searchController.text.trim().toLowerCase();
      if (q != _searchQuery && mounted) setState(() => _searchQuery = q);
    });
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
    // Same conditions the floating chip row below actually uses to decide
    // what's on screen - never a step for a button this run of the tour
    // won't show.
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

  // 2026-12-25, new alongside the floating search bar - the SAME filtered
  // set feeds both the map's own pins and the list view, so switching
  // "Hide map"/"Show map" never shows a different set of churches than
  // what you were just looking at. Matches on name OR address, case
  // insensitive - a street/suburb search ("Vredenburg") is just as
  // useful here as a church name.
  List<Church> get _visibleChurches {
    final list = _sortedChurches;
    if (_searchQuery.isEmpty) return list;
    return list.where((c) =>
        c.name.toLowerCase().contains(_searchQuery) ||
        c.address.toLowerCase().contains(_searchQuery)).toList();
  }

  // Project owner's own screenshot ask: "remove the line about the
  // distance" - "Showing distance from your location." was a plain
  // success acknowledgement, not something actionable (the distance
  // itself is already on every pin/card) - genuinely useful states
  // (locating, services off, permission denied) still show. Only hides
  // it from the new floating map-mode chrome - list mode's own status
  // banner is untouched.
  String? get _floatingStatusMessage {
    if (_statusMessage.isEmpty || _statusMessage == 'Showing distance from your location.') return null;
    return _statusMessage;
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
    _searchController.dispose();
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
    final selected = _selectedChurch;
    if (selected != null) {
      // A church was already selected before we had a real position (or
      // while re-granting after a denial) - refit around both points now
      // that there's a real "from" to draw a route from, instead of
      // leaving the camera wherever it was centred on the church alone.
      await _refreshRoute();
      _fitSelectedChurchView(selected, useRoute: true);
    } else {
      // 2026-12-25, project owner's own repro ("Something pushes the map
      // back to the zoomed out, but when it loads the location it zoomed
      // well") - this screen's initial build (`initialZoom: 12`, see
      // _buildFullMap's own doc comment) already fixed the exact same
      // "regional/province scale, looks far" complaint once; this is the
      // other place that same zoom level 10 was hard-coded, firing a
      // moment later once GPS actually resolves and silently undoing it -
      // the good zoom-12 view was never pushed back by anything else, it
      // was this. 12 for the same reason as that fix and as
      // _fitSelectedChurchView's own single-point case just below: close
      // enough to see nearby churches as more than dots, not fitting any
      // real bounds.
      _safeMove(LatLng(pos.latitude, pos.longitude), 12);
      await _refreshRoute();
    }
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
    final selecting = _selectedChurchId != c.id;
    setState(() => _selectedChurchId = selecting ? c.id : null);
    if (selecting) {
      _fitSelectedChurchView(c);
      _refreshRoute().then((_) => _fitSelectedChurchView(c, useRoute: true));
    } else {
      setState(() => _routePoints = null);
    }
  }

  // Project owner's own screenshot, 2026-12-25: "Fix the map to show full
  // navigation route on screen" - selecting a church used to just
  // _safeMove to the church's own point at a fixed zoom 12, with no
  // regard for where the user's own position was, or for how much of the
  // map the floating chrome/bottom sheet now cover - the route itself
  // (drawn by _refreshRoute, once it resolves) could easily run straight
  // off the edge of what was actually still visible, exactly like the
  // screenshot showed. Called twice from _selectChurch above: once
  // immediately (fits the straight line between the two points, so
  // there's no dead time with no route visible at all), and again once
  // _refreshRoute resolves (refits around the real road-following
  // polyline, which can bow out wider than the straight line between the
  // endpoints) - so the WHOLE line stays on screen either way, not just
  // an endpoint.
  //
  // `useRoute: true` only once `_refreshRoute` has actually resolved FOR
  // THIS SAME CHURCH - switching selection from one church straight to
  // another without deselecting first leaves `_routePoints` holding the
  // PREVIOUS church's route for as long as the new one is still being
  // fetched (`_refreshRoute` only clears it when there's no selection at
  // all, not when the selection merely changes - see its own doc
  // comment). Using that stale route to fit bounds here would jump the
  // camera toward wherever the old church was, not the new one, for a
  // split second - defaulting to straight endpoints avoids that, and the
  // second, `useRoute: true` call once the real route is back corrects
  // the fit to the actual road-following path.
  void _fitSelectedChurchView(Church c, {bool useRoute = false}) {
    if (!_mapReady) return;
    final churchPoint = LatLng(c.geopoint.latitude, c.geopoint.longitude);
    final route = useRoute ? _routePoints : null;
    final points = (route != null && route.length > 1)
        ? route
        : (_userPosition != null
            ? [LatLng(_userPosition!.latitude, _userPosition!.longitude), churchPoint]
            : [churchPoint]);
    if (points.length == 1) {
      _mapController.move(churchPoint, 14);
      return;
    }
    final bounds = LatLngBounds.fromPoints(points);
    if (bounds.north == bounds.south && bounds.east == bounds.west) {
      _mapController.move(churchPoint, 14);
      return;
    }
    // Generous, asymmetric padding - the top chrome (search bar + chip
    // row) and the bottom sheet both cover real screen space once a
    // church is selected, so a plain even padding would still let either
    // end of the route hide underneath them.
    _mapController.fitCamera(CameraFit.bounds(
      bounds: bounds,
      padding: const EdgeInsets.fromLTRB(40, 260, 40, 300),
    ));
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

  // ===========================================================================
  // 2026-12-25 redesign - project owner's own ask, with 3 screenshots of the
  // native Google Maps app: "I want my map page to look like this... Full
  // map... just our style cute and amazing... shown on a map or as a list if
  // the map is off." Confirmed first (AskUserQuestion) that this is a UI
  // restyle only - keeps the existing free flutter_map/efunda_maps engine,
  // no Google Maps SDK/API key/billing - and previewed as an interactive
  // mockup (a separate Design canvas) before any of this was written, since
  // this screen has already had 2+ rounds of guessed-wrong icon-alignment
  // fixes this engagement and a big visual rewrite sight-unseen was too
  // risky to get right first time from text alone.
  //
  // Two genuinely different layouts now, chosen by the exact same
  // _mapSectionVisible this screen already had:
  //  - map visible: the map fills the ENTIRE tab (no solid banner above it
  //    at all - PageHeaderRegistrar gets an empty header for this case),
  //    with the search bar, the real "Use my location"/"Show all"/"Can I
  //    make it?" buttons (unchanged functionality, just restyled as
  //    frosted-glass pills), the daily verse card and the feasible-masses
  //    banner all floating on top of it, and a bottom sheet (replacing the
  //    old small top-left card) when a church is selected.
  //  - map hidden (manually, or because location was denied): the original
  //    solid header banner and the always-available church list below it,
  //    basically unchanged from before this round.
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final mapVisible = _mapSectionVisible;

    // Only used in list mode (below) - map mode floats its own chrome
    // directly over the map instead, so PageHeaderRegistrar gets nothing
    // to show for this tab while that's happening.
    final listHeader = Container(
      width: double.infinity,
      color: _stone,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Center(
              child: AppLogo(horizontal: true, iconSize: 12, fontSize: 10, iconColor: Colors.white70, textColor: Colors.white70),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Find a Church', style: TextStyle(color: Colors.white, fontSize: 22, fontFamily: appSerif)),
                    const SizedBox(height: 2),
                    Text('Real coordinates, live distance from wherever you are.',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                  ],
                ),
              ),
              const ProfileMenuButton(embedded: true),
            ],
          ),
          const SizedBox(height: 10),
          _searchField(dark: true),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_locationGranted != true)
                FilledButton.icon(
                  key: _useLocationKey,
                  style: FilledButton.styleFrom(backgroundColor: _brass, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                  onPressed: _useMyLocation,
                  icon: const Icon(Icons.my_location, size: 15),
                  label: const Text('Use my location', style: TextStyle(fontSize: 12)),
                ),
              if (_locationGranted != false) ...[
                OutlinedButton.icon(
                  key: _hideMapKey,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), visualDensity: VisualDensity.compact),
                  onPressed: () {
                    setState(() => _mapVisible = !_mapVisible);
                    mapIsShowingMapNotifier.value = _mapVisible;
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

    final header = mapVisible ? const SizedBox.shrink() : listHeader;

    return Scaffold(
      body: SafeArea(
        top: !mapVisible,
        bottom: false,
        // Map mode draws its own SafeArea-aware padding inside the Stack
        // below (the map itself should still run up under the status
        // bar, same as Google's own app) - list mode keeps the normal
        // SafeArea the rest of the app uses.
        child: Column(
          children: [
            PageHeaderRegistrar(tabIndex: 0, header: header),
            // 2026-12-27: content for this (mapHelpItems/mapHelpSummary/
            // mapHelpDocsUrl, page_help_content.dart) was already written in
            // the 2026-12-25 "help on every page, Map included" round, but
            // never actually got wired into this screen - the Help rail has
            // been showing nothing for Map ever since. Plugging in the
            // existing content now, not writing new content.
            PageHelpMenuRegistrar(
              tabIndex: 0,
              pageName: 'Map',
              items: mapHelpItems(context),
              docsUrl: mapHelpDocsUrl,
              summary: mapHelpSummary,
            ),

            if (!mapVisible) ...[
              const _DailyVerseCard(),
              if (_feasibleMasses != null) _feasibleMassesBanner(),
              if (_showMapHiddenMessage)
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
            ],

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
            else if (mapVisible)
              Expanded(child: _buildFullMap())
            else
              Expanded(
                child: CenteredContent(
                  child: _visibleChurches.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text('No churches match "${_searchController.text}"', textAlign: TextAlign.center),
                          ),
                        )
                      : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _visibleChurches.length,
                  itemBuilder: (context, i) {
                    final c = _visibleChurches[i];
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
        ),
      ),
    );
  }

  // A plain TextField for both modes - `dark` just swaps which side of
  // the brand palette it sits on (white-on-stone in the list header vs
  // near-black-on-frosted-glass floating over the map). Bound to the
  // same controller either way, so typing a search in one mode and
  // switching to the other keeps it.
  Widget _searchField({required bool dark}) {
    return TextField(
      controller: _searchController,
      style: TextStyle(fontSize: 14, color: dark ? Colors.white : _stone),
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: Icon(Icons.search, size: 20, color: dark ? Colors.white70 : _brass),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: Icon(Icons.close, size: 18, color: dark ? Colors.white70 : Colors.black45),
                onPressed: () => _searchController.clear(),
              ),
        hintText: 'Search churches, parishes...',
        hintStyle: TextStyle(color: dark ? Colors.white60 : Colors.black45, fontSize: 14),
        filled: dark,
        fillColor: dark ? Colors.white.withValues(alpha: 0.12) : null,
        border: dark
            ? OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none)
            : InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      ),
    );
  }

  // Restyled, rounded version of the same banner shown in list mode,
  // floating over the map instead of spanning the full width.
  Widget _feasibleMassesBanner({bool floating = false}) {
    final empty = _feasibleMasses!.isEmpty;
    final content = Container(
      width: floating ? null : double.infinity,
      decoration: floating
          ? BoxDecoration(
              color: (empty ? ((_tomorrowFallback?.isNotEmpty ?? false) ? Colors.amber.shade50 : Colors.red.shade50) : Colors.green.shade50).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(16),
            )
          : BoxDecoration(color: empty ? ((_tomorrowFallback?.isNotEmpty ?? false) ? Colors.amber.shade50 : Colors.red.shade50) : Colors.green.shade50),
      padding: const EdgeInsets.all(14),
      child: empty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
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
              mainAxisSize: MainAxisSize.min,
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
    );
    if (!floating) return content;
    return _GlassCard(borderRadius: BorderRadius.circular(16), padding: EdgeInsets.zero, opaque: true, child: content);
  }

  // Circular colour-coded pin (white icon on a coloured, white-ringed
  // disc) - the "cute and amazing" upgrade from the old bare Material
  // icon the map used to plot directly, matching the look project owner
  // approved on the mockup.
  Widget _pin(Church c) {
    final color = _colorForBuildingType(c.buildingType);
    final selected = _selectedChurchId == c.id;
    return GestureDetector(
      onTap: () => _selectChurch(c),
      child: Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: selected ? _stone : color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Icon(_iconForBuildingType(c.buildingType), color: Colors.white, size: 18),
      ),
    );
  }

  // The full-bleed map: project owner's own ask ("Full map"). Everything
  // that used to sit in a solid header banner above a boxed-in 320px map
  // now floats directly on top of it instead, Google-Maps-style, in the
  // app's own stone/brass/paper palette rather than Google's blue.
  Widget _buildFullMap() {
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _churches!.isNotEmpty
                ? LatLng(_churches!.first.geopoint.latitude, _churches!.first.geopoint.longitude)
                : const LatLng(-30.5595, 22.9375),
            // 2026-12-25, project owner's own screenshot feedback ("zoom
            // map in a bit it looks far") - 10 is regional/province scale,
            // which left the two nearest churches looking like small dots
            // with a lot of empty map around them on first load. 12 is
            // what _fitSelectedChurchView used to treat as "close enough"
            // to centre on a single church before its own 2026-12-25 fix
            // (see that method's comment just above it) - reusing the same
            // number here for the same reason, not fitting any bounds.
            initialZoom: 12,
            onTap: (_, __) => setState(() { _selectedChurchId = null; _routePoints = null; }),
            // flutter_map's own signal that the MapController is now
            // actually safe to use - see the long comment on `_mapReady`
            // above for why this was missing and what it broke. Replays
            // whatever `_safeMove` queued (most commonly `_useMyLocation()`
            // finishing before this widget had rendered at all) the
            // instant it's safe.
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
                ..._visibleChurches.map((c) => Marker(
                      point: LatLng(c.geopoint.latitude, c.geopoint.longitude),
                      width: 38, height: 38,
                      child: _pin(c),
                    )),
              ],
            ),
          ],
        ),

        // Floating top chrome: search bar, then a horizontally-scrolling
        // row of the same real buttons the old solid header had (Use my
        // location / Show all / Can I make it?), now frosted glass pills
        // instead of flat Wrap chips. "Hide map" moved to its own round
        // button further down (see _buildFloatingButtons) - the one piece
        // of the mockup's map/list toggle concept that maps onto a real,
        // already-working feature.
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _GlassCard(
                  borderRadius: BorderRadius.circular(28),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: _searchField(dark: false)),
                      const SizedBox(width: 6),
                      // Project owner's own screenshot, 2026-12-25: "the
                      // profile is not visible" - `embedded: true` renders a
                      // plain WHITE icon with no circle underneath it (see
                      // profile_menu_button.dart's own doc comment - that
                      // mode was built for sitting on the dark stone header,
                      // same as the rest of this screen's icons used to).
                      // Floating here on a near-white frosted glass bar, a
                      // white-on-white icon is exactly invisible - the
                      // default (non-embedded) mode is the one actually
                      // meant to float on its own: a solid paper-coloured
                      // circle with real elevation, visible on any
                      // background, which is what every other floating
                      // overlay button in the app already uses it for.
                      const ProfileMenuButton(),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Project owner's own screenshot ask: "search suggestions."
                // While there's text in the box, the rest of the floating
                // chrome (quick-action chips, daily verse, feasible-masses
                // banner, status line) steps aside for a results list of
                // matching churches instead - same idea as typing into
                // Google Maps' own search box. Clears and reverts the
                // instant the box is emptied again.
                if (_searchQuery.isNotEmpty)
                  _buildSearchSuggestions()
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (_locationGranted != true) ...[
                          _glassChip(
                            chipKey: _useLocationKey,
                            onPressed: _useMyLocation,
                            icon: const Icon(Icons.my_location, size: 15, color: Colors.white),
                            label: 'Use my location',
                            filled: true,
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (_selectedChurchId != null) ...[
                          _glassChip(
                            onPressed: _showAll,
                            icon: const Icon(Icons.zoom_out_map, size: 15, color: _stone),
                            label: 'Show all',
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (_locationGranted != false)
                          _glassChip(
                            chipKey: _canIMakeItKey,
                            onPressed: _checkingFeasibility ? null : _checkCanIStillMakeIt,
                            icon: _checkingFeasibility
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _brass))
                                : const Icon(Icons.access_time_filled, size: 15, color: _brass),
                            label: 'Can I make it?',
                          ),
                      ],
                    ),
                  ),
                  // Daily verse card - always shown in list mode (below), so
                  // it needs an equivalent here too rather than quietly
                  // vanishing whenever the map is visible. Reuses the exact
                  // same widget (its own solid paperDark card) rather than a
                  // second, separately-maintained "floating" variant -
                  // clipping its square corners into the chrome's own
                  // rounded shape is enough to read as one more floating
                  // card, same family as the search bar and chip row above
                  // it.
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.all(Radius.circular(16)),
                      child: _DailyVerseCard(),
                    ),
                  ),
                  if (_feasibleMasses != null || _floatingStatusMessage != null) const SizedBox(height: 10),
                  if (_feasibleMasses != null) _feasibleMassesBanner(floating: true),
                  if (_floatingStatusMessage != null) ...[
                    if (_feasibleMasses != null) const SizedBox(height: 8),
                    _GlassCard(
                      borderRadius: BorderRadius.circular(14),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      opaque: true,
                      child: Text(_floatingStatusMessage!, style: const TextStyle(fontSize: 12, color: _stone)),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),

        // Zoom controls - kept (not every visitor is on a touchscreen;
        // this is primarily a Flutter Web app) but nudged down from their
        // old top-left spot so they never collide with the taller
        // floating chrome above.
        Positioned(
          top: 190, left: 14,
          child: Column(
            children: [
              _squareMapButton(icon: Icons.add, onTap: _zoomIn),
              const SizedBox(height: 4),
              _squareMapButton(icon: Icons.remove, onTap: _zoomOut),
            ],
          ),
        ),

        _buildFloatingButtons(),

        Positioned(
          bottom: _bottomChromeHeight > 0 ? _bottomChromeHeight + 6 : 6,
          left: 6,
          child: const PoweredByBadge(light: true),
        ),

        if (_selectedChurch != null)
          _buildBottomSheet(_selectedChurch!)
        else if (_visibleChurches.isNotEmpty)
          _buildChurchCarousel(),
      ],
    );
  }

  // How much space the bottom of the screen gives up right now to either
  // the full selected-church sheet or the suggestions carousel - shared
  // by both of them and by the floating round button/attribution badge
  // above, so none of those three ever overlap whichever one is showing.
  double get _bottomChromeHeight {
    if (_selectedChurch != null) return 200;
    if (_visibleChurches.isNotEmpty) return 148;
    return 0;
  }

  Widget _squareMapButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: _stone),
        ),
      ),
    );
  }

  Widget _glassChip({
    Key? chipKey,
    required VoidCallback? onPressed,
    required Widget icon,
    required String label,
    bool filled = false,
  }) {
    return _GlassCard(
      key: chipKey,
      borderRadius: BorderRadius.circular(20),
      padding: EdgeInsets.zero,
      color: filled ? _stone.withValues(alpha: 0.95) : null,
      opaque: filled,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: filled ? Colors.white : _stone)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Floating round buttons on the right edge - mirrors the mockup's FAB
  // stack. Only one real action lives here for now: the same "Hide map"
  // toggle the solid header used to have as its own chip, repositioned
  // here so it reads as the map-mode equivalent of the mockup's map/list
  // switch, rather than duplicating "Use my location"/"Can I make it?"
  // in two different places on screen at once.
  Widget _buildFloatingButtons() {
    return Positioned(
      right: 14,
      bottom: _bottomChromeHeight > 0 ? _bottomChromeHeight + 14 : 24,
      child: _GlassCard(
        key: _hideMapKey,
        borderRadius: BorderRadius.circular(14),
        padding: EdgeInsets.zero,
        opaque: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              setState(() => _mapVisible = !_mapVisible);
              mapIsShowingMapNotifier.value = _mapVisible;
              _mapMessageHideTimer?.cancel();
              if (!_mapVisible) {
                setState(() => _showMapHiddenMessage = true);
                _mapMessageHideTimer = Timer(const Duration(seconds: 10), () {
                  if (mounted) setState(() => _showMapHiddenMessage = false);
                });
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(11),
              child: Icon(_mapVisible ? Icons.view_list_outlined : Icons.map, size: 22, color: _stone),
            ),
          ),
        ),
      ),
    );
  }

  // Bottom sheet for the selected church - replaces the old small
  // top-left card (project owner's mockup showed this sliding up from
  // the bottom, like Google's own place card). Same information, same
  // "Get Directions"/"More Info" actions the list view's own expanded
  // card already uses, just in the new shape.
  //
  // Project owner's own screenshot ask, 2026-12-25: "make this smaller
  // and centered, so that it looks nice" - edge-to-edge full width reads
  // fine on an actual phone, but on this wide a browser window it
  // stretched the card absurdly wide. Centered via a max-width cap
  // (Center + ConstrainedBox) rather than a fixed width - on a real phone
  // (narrower than the cap) it still fills the available width exactly
  // as before, only a wide desktop window sees it shrink and centre.
  // Also genuinely smaller, not just narrower: tighter padding, a
  // shorter photo, a smaller avatar/name, and floats with a small gap off
  // the bottom edge with all four corners rounded instead of sitting
  // flush like a true mobile bottom sheet.
  Widget _buildBottomSheet(Church c) {
    final dist = _distanceKm(c);
    final next = _nextFor(c.id);
    return Positioned(
      left: 0, right: 0, bottom: 10,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            elevation: 12,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 32, height: 4, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(2))),
                  // Project owner's own screenshot ask: "pictures if the
                  // church has ones" - reuses the same admin-uploaded
                  // photoUrl the church's own detail page already shows;
                  // most churches won't have one yet (it's optional - see
                  // church.dart's own doc comment), so this whole block
                  // simply isn't there for those, rather than a
                  // broken-image placeholder.
                  if (c.photoUrl != null && c.photoUrl!.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        c.photoUrl!,
                        width: double.infinity,
                        height: 84,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(color: _colorForBuildingType(c.buildingType), shape: BoxShape.circle, border: Border.all(color: _brass, width: 2)),
                        child: Icon(_iconForBuildingType(c.buildingType), color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name, style: const TextStyle(fontFamily: appSerif, fontSize: 15, color: AppColors.stoneDark, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.location_on, size: 11, color: Colors.black54),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    dist != null ? '${c.address} · ${dist.toStringAsFixed(1)} km' : c.address,
                                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              next != null ? _formatNext(next) : 'No upcoming service listed',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF2E7D4F)),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 16),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => setState(() { _selectedChurchId = null; _routePoints = null; }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: _stone, padding: const EdgeInsets.symmetric(vertical: 9)),
                          onPressed: () => _showRouteFor(c),
                          icon: const Icon(Icons.directions, size: 15),
                          label: const Text('Get Directions', style: TextStyle(fontSize: 12.5)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(side: const BorderSide(color: _brass, width: 1.4), padding: const EdgeInsets.symmetric(vertical: 9)),
                          onPressed: () => ChurchDetailScreen.open(context, parishId: c.parishId, churchId: c.id, backLabel: 'Map', backTo: '/map'),
                          child: const Text('More Info', style: TextStyle(fontSize: 12.5)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Project owner's own screenshot ask: "search suggestions" - shown in
  // place of the quick-action chips/daily verse/feasible-masses banner
  // the moment there's text in the search box (see the `if
  // (_searchQuery.isNotEmpty)` switch in `build` above), listing whatever
  // `_visibleChurches` already filtered down to - the exact same list the
  // map's own pins are using at that moment, so tapping a result and
  // looking at the map behind it never disagree with each other. Tapping
  // a result clears the search and opens its full bottom sheet, same as
  // tapping its pin would.
  Widget _buildSearchSuggestions() {
    final matches = _visibleChurches.take(6).toList();
    return _GlassCard(
      borderRadius: BorderRadius.circular(18),
      padding: EdgeInsets.zero,
      opaque: true,
      child: matches.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No churches match your search', style: TextStyle(fontSize: 13, color: Colors.black54)),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in matches)
                  ListTile(
                    dense: true,
                    leading: Icon(_iconForBuildingType(c.buildingType), color: _colorForBuildingType(c.buildingType)),
                    title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(c.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      _searchController.clear();
                      FocusScope.of(context).unfocus();
                      _selectChurch(c);
                    },
                  ),
              ],
            ),
    );
  }

  // Project owner's own screenshot ask: "show the list of churches at the
  // bottom tile like maps shows suggestions" - Google's own horizontally
  // scrollable strip of result cards. Shown instead of (never alongside)
  // the full bottom sheet - see `_bottomChromeHeight`/the `if
  // (_selectedChurch != null) ... else if` switch in `build` above -
  // since nothing is selected while this is showing. Tapping a card opens
  // its full bottom sheet right away (_selectChurch), same as tapping
  // that church's own pin would.
  //
  // Follow-up screenshot, 2026-12-25: "make them small so that more can
  // fit on the screen" - each card used to size itself to almost the
  // full browser width (a PageView, one card filling nearly the whole
  // viewport at a time, built for a phone-width screen) - fine on an
  // actual phone, but on a wide desktop window it showed one giant card
  // with barely a sliver of the next one peeking in. Fixed-width cards in
  // a plain horizontal list instead - several fit side by side no matter
  // how wide the window is, same as Google's own result cards do.
  Widget _buildChurchCarousel() {
    final churches = _visibleChurches;
    return Positioned(
      left: 0, right: 0, bottom: 0,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 128,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            itemCount: churches.length,
            itemBuilder: (context, i) {
              final c = churches[i];
              final dist = _distanceKm(c);
              final next = _nextFor(c.id);
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(
                  width: 250,
                  child: Material(
                    elevation: 5,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _selectChurch(c),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (c.photoUrl != null && c.photoUrl!.isNotEmpty)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(c.photoUrl!, width: 60, height: 60, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => _carouselPlaceholderIcon(c)),
                              )
                            else
                              _carouselPlaceholderIcon(c),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(c.name, style: const TextStyle(fontFamily: appSerif, fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.stoneDark), maxLines: 2, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 4),
                                  Text(
                                    dist != null ? '${dist.toStringAsFixed(1)} km away' : c.address,
                                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    next != null ? _formatNext(next) : 'No upcoming service',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF2E7D4F)),
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _carouselPlaceholderIcon(Church c) => Container(
        width: 60, height: 60,
        decoration: BoxDecoration(color: _colorForBuildingType(c.buildingType), shape: BoxShape.circle),
        child: Icon(_iconForBuildingType(c.buildingType), color: Colors.white, size: 26),
      );
}

// Small frosted-glass container shared by every piece of floating chrome
// over the map (search bar, chip pills, cards, round buttons) - 2026-12-25
// redesign, one place to keep that look consistent instead of repeating
// the blur/decoration boilerplate at every call site.
class _GlassCard extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final Color? color;
  // Skips the blur for small/short-lived pieces (chips, the status
  // message) where a plain near-opaque fill reads just as well and is
  // cheaper to paint repeatedly while the map underneath keeps moving.
  final bool opaque;
  const _GlassCard({super.key, required this.child, required this.borderRadius, required this.padding, this.color, this.opaque = false});

  @override
  Widget build(BuildContext context) {
    final fill = color ?? Colors.white.withValues(alpha: opaque ? 0.95 : 0.86);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: child,
    );
    if (opaque) {
      return ClipRRect(borderRadius: borderRadius, child: content);
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: content,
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
