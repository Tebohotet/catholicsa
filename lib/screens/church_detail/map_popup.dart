import 'package:flutter/material.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';

import 'package:efunda_maps/efunda_maps.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/church.dart';

class MapPopupDialog extends StatefulWidget {
  final Church church;
  const MapPopupDialog({super.key, required this.church});

  @override
  State<MapPopupDialog> createState() => _MapPopupDialogState();
}

class _MapPopupDialogState extends State<MapPopupDialog> {
  final _mapController = MapController();
  Position? _userPosition;
  GeoRoute? _route;
  bool _routeIsEstimate = false;
  GeoTravelMode _mode = GeoTravelMode.drive;
  bool _locating = false;
  bool _routeUnavailable = false;

  // Project owner's own ask (2026-12-06): "when I click get directions,
  // I get out of the app, I need to be in the app to do everything, is
  // that possible?" This dialog already had everything needed to show a
  // real road-following route right here on an embedded map - it just
  // used to sit one tap behind "Use my location", while the much more
  // prominent "Get Directions" button (in every place this dialog is
  // opened from) skipped straight to launching Google/Apple Maps
  // instead. Fetching location - and the route - automatically the
  // moment this dialog opens means staying in the app is now the
  // default, not an extra step; the external map is still one tap away
  // below, for whoever genuinely wants full turn-by-turn/live traffic,
  // just no longer the only obvious option.
  //
  // Follow-up ask (2026-12-11): "I need to drive, walk, cycle there, not
  // to depend on another app... time and all the details." Added the
  // drive/walk/cycle switcher below and now show real road distance +
  // travel time per mode (not just the straight-line distance this
  // dialog used to show), via efunda_maps' GeoTravelMode. The external
  // "Open in Maps app" link stays as a fallback for whoever wants full
  // turn-by-turn/live traffic - it's not removed, just no longer the
  // only way to get a real answer to "how long will this take".
  //
  // Same-day follow-up: "Will it be able to tell to turn left?" - not
  // from this popup alone (it only ever showed an overview line + a
  // static route). Added a "Navigate" button that opens efunda_maps'
  // TurnByTurnScreen - the exact live-GPS, "Turn left onto Main Road"
  // screen already built and working for Ilapha's drivers, reused here
  // as-is rather than building a second one. Honest limit carried over
  // from TurnByTurnScreen itself: it always routes by driving (it
  // doesn't yet take a GeoTravelMode) - the Drive/Walk/Cycle switcher
  // above only governs this dialog's own overview line and map, not
  // the live navigation screen, until TurnByTurnScreen is taught modes
  // too (a separate, small efunda_maps change, not done here).
  //
  // Bad-news-first follow-up, project owner's own screenshots, same day:
  // "Why is the time the same even for walking?" Found the real cause -
  // this project has no Geoapify key configured in its live build, so
  // every request actually goes through OSRM's free demo server, which
  // genuinely only routes driving; asked for walking/cycling, it was
  // silently returning the SAME driving route mislabeled, not an error.
  // `getRouteDetails` now catches this itself (see its own doc comment in
  // community_search_service.dart) and returns an honestly-labelled
  // straight-line + typical-speed ESTIMATE for walk/cycle instead - this
  // dialog shows "(estimated)" next to the time for those, and skips
  // drawing a route line for them (a straight line on the map would look
  // like a real, likely-wrong, path). Driving is unaffected.
  @override
  void initState() {
    super.initState();
    _useMyLocation();
  }

  double? get _distanceKm {
    if (_userPosition == null) return null;
    return Geolocator.distanceBetween(
          _userPosition!.latitude, _userPosition!.longitude,
          widget.church.geopoint.latitude, widget.church.geopoint.longitude,
        ) /
        1000;
  }

  String get _modeLabel => switch (_mode) {
        GeoTravelMode.drive => 'drive',
        GeoTravelMode.walk => 'walk',
        GeoTravelMode.cycle => 'cycle',
      };

  // Real road distance + time for the selected mode, once we have a route.
  // Falls back to the straight-line text below while this is null. Marked
  // "(estimated)" when it's a straight-line + typical-speed guess, not a
  // real routed answer - see the class doc comment above for why that
  // happens (no Geoapify key configured, so walk/cycle have no real router).
  String? get _routeSummary {
    if (_route == null) return null;
    final mins = _route!.minutes.round();
    final timeText = mins < 60 ? '$mins min' : '${(mins / 60).floor()} h ${mins % 60} min';
    final estimateNote = _routeIsEstimate ? ' (estimated)' : '';
    return '${_route!.km.toStringAsFixed(1)} km • $timeText to $_modeLabel$estimateNote';
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition();
      if (mounted) {
        setState(() => _userPosition = pos);
        final churchPoint = LatLng(widget.church.geopoint.latitude, widget.church.geopoint.longitude);
        final userPoint = LatLng(pos.latitude, pos.longitude);
        _mapController.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([churchPoint, userPoint]),
          padding: const EdgeInsets.all(40),
        ));
        // Fetch the actual road-following route (line + distance + time
        // together), not just a straight line.
        await _fetchRoute();
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // Re-fetches just the route for the current mode - no location lookup or
  // camera move - so switching drive/walk/cycle, or tapping refresh, stays
  // quick once we already know where the user is.
  Future<void> _fetchRoute() async {
    if (_userPosition == null) return;
    final churchPoint = LatLng(widget.church.geopoint.latitude, widget.church.geopoint.longitude);
    final userPoint = LatLng(_userPosition!.latitude, _userPosition!.longitude);
    final result = await FirestoreService().getRouteDetails(userPoint, churchPoint, mode: _mode);
    if (!mounted) return;
    setState(() {
      _route = result?.route;
      _routeIsEstimate = result?.isEstimate ?? false;
      _routeUnavailable = result == null;
    });
  }

  Future<void> _onModeChanged(GeoTravelMode mode) async {
    if (mode == _mode || _locating) return;
    setState(() => _mode = mode);
    if (_userPosition == null) return;
    setState(() => _locating = true);
    await _fetchRoute();
    if (mounted) setState(() => _locating = false);
  }

  void _zoomIn() {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + 1);
  }

  void _zoomOut() {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom - 1);
  }

  Future<void> _openDirections() async {
    final travelmode = switch (_mode) {
      GeoTravelMode.drive => 'driving',
      GeoTravelMode.walk => 'walking',
      GeoTravelMode.cycle => 'bicycling',
    };
    final url = 'https://www.google.com/maps/dir/?api=1&destination=${widget.church.geopoint.latitude},${widget.church.geopoint.longitude}&travelmode=$travelmode';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  // Opens the same live, turn-by-turn screen Ilapha's drivers already use -
  // closes this popup first (captures the Navigator before popping, since
  // the dialog's own context goes away the moment it's popped) and pushes
  // TurnByTurnScreen on top of whatever's underneath (the church page).
  //
  // "I need her to speak" (2026-12-13), after the project owner's own
  // screenshot showed Navigate genuinely working - real route, real turns,
  // the new zoom buttons - but silent, no voice at all. Real, confirmed
  // cause, not a guess: GeoVoice's own doc comment already says "on iPhone
  // browsers the first words must follow a tap", and the project owner's
  // screenshots are from an iPhone. Every other _say() call in
  // TurnByTurnScreen happens later, asynchronously (a GPS fix, a route
  // finishing loading) - which iOS Safari silently refuses to ever speak
  // unless something was already spoken directly from a tap first in that
  // same page session. Nothing on this screen ever did that, so voice was
  // never actually going to be heard on an iPhone, regardless of the
  // `voice: true` default. Fixed by saying the trip's first line right
  // here, directly inside this button's own tap handler - this also
  // happens to be exactly the friendly "you're off" announcement asked
  // for ("put on your safety belt").
  void _startNavigation() {
    GeoVoice.say(
      "Let's go to ${widget.church.name}. Fasten your seatbelt.",
      lang: 'en',
      english: "Let's go to ${widget.church.name}. Fasten your seatbelt.",
    );
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(
      builder: (_) => TurnByTurnScreen(
        to: LatLng(widget.church.geopoint.latitude, widget.church.geopoint.longitude),
        toName: widget.church.name,
        purpose: 'Visit',
        color: AppColors.stone,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final churchPoint = LatLng(widget.church.geopoint.latitude, widget.church.geopoint.longitude);
    return Dialog(
      backgroundColor: AppColors.paper,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(child: Text(widget.church.name, style: const TextStyle(fontFamily: appSerif, fontSize: 16))),
                  IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            if (_distanceKm != null)
              Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 6),
                child: Text(
                  _routeSummary ??
                      (_routeUnavailable
                          ? '${_distanceKm!.toStringAsFixed(1)} km from your location (straight-line — route unavailable right now)'
                          : '${_distanceKm!.toStringAsFixed(1)} km from your location'),
                  style: const TextStyle(fontSize: 12, color: AppColors.brass, fontWeight: FontWeight.w600),
                ),
              ),
            if (_userPosition != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedButton<GeoTravelMode>(
                  segments: const [
                    ButtonSegment(value: GeoTravelMode.drive, icon: Icon(Icons.directions_car, size: 16), label: Text('Drive')),
                    ButtonSegment(value: GeoTravelMode.walk, icon: Icon(Icons.directions_walk, size: 16), label: Text('Walk')),
                    ButtonSegment(value: GeoTravelMode.cycle, icon: Icon(Icons.directions_bike, size: 16), label: Text('Cycle')),
                  ],
                  selected: {_mode},
                  showSelectedIcon: false,
                  onSelectionChanged: (sel) => _onModeChanged(sel.first),
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    selectedBackgroundColor: AppColors.stone,
                    selectedForegroundColor: Colors.white,
                  ),
                ),
              ),
            SizedBox(
              height: 240,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(initialCenter: churchPoint, initialZoom: 14),
                    children: [
                      const GeoTileLayer(),
                        const GeoAttribution(),
                      if (_route != null && !_routeIsEstimate)
                        PolylineLayer(polylines: [
                          Polyline(points: _route!.line, strokeWidth: 4, color: AppColors.stone),
                        ]),
                      MarkerLayer(markers: [
                        Marker(point: churchPoint, width: 36, height: 36, child: const Icon(Icons.location_on, color: AppColors.brass, size: 36)),
                        if (_userPosition != null)
                          Marker(
                            point: LatLng(_userPosition!.latitude, _userPosition!.longitude),
                            width: 18, height: 18,
                            child: Container(decoration: BoxDecoration(color: AppColors.stone, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
                          ),
                      ]),
                    ],
                  ),
                  Positioned(
                    top: 8, left: 8,
                    child: Column(
                      children: [
                        _zoomButton(Icons.add, _zoomIn),
                        const SizedBox(height: 4),
                        _zoomButton(Icons.remove, _zoomOut),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.stone),
                  onPressed: _locating ? null : _useMyLocation,
                  icon: _locating
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.my_location, size: 17),
                  label: Text(_locating ? 'Finding your location…' : (_userPosition != null ? 'Route shown above - tap to refresh' : 'Show route here in the app')),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
                  onPressed: _startNavigation,
                  icon: const Icon(Icons.navigation, size: 17),
                  label: const Text('Navigate - turn-by-turn, stays in the app'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Center(
                child: TextButton.icon(
                  onPressed: _openDirections,
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: const Text('Open in Maps app instead (leaves CatholicSA)', style: TextStyle(fontSize: 12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _zoomButton(IconData icon, VoidCallback onTap) {
    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 30, height: 30,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
          child: Icon(icon, size: 16),
        ),
      ),
    );
  }
}
