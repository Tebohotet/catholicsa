import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'geo_service.dart';
import 'models.dart';
import 'widgets.dart';

/// In-app turn-by-turn, so people never leave your app for another maps app.
/// Follows the phone's GPS, draws the road to [to], shows the next turn, and finds a new road when the driver leaves it.
class TurnByTurnScreen extends StatefulWidget {
  final LatLng to;
  final String toName;
  /// e.g. "Pickup", "Drop-off", "Collect", "Deliver".
  final String purpose;
  /// The colour of the top banner (your brand colour).
  final Color color;
  const TurnByTurnScreen({super.key, required this.to, required this.toName, required this.purpose, this.color = const Color(0xFF0D5F5B)});

  @override
  State<TurnByTurnScreen> createState() => _TurnByTurnScreenState();
}

class _TurnByTurnScreenState extends State<TurnByTurnScreen> {
  final map = MapController();
  StreamSubscription<Position>? _sub;
  LatLng? me;
  double heading = 0;
  GeoRoute? road;
  int stepIndex = 0;
  bool follow = true, routing = false;
  DateTime routedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? problem;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  Future<void> _start() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      setState(() => problem = 'Allow location for Ilapha to navigate.');
      return;
    }
    _sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 5))
        .listen(_onFix, onError: (_) => setState(() => problem = 'No GPS signal.'));
  }

  void _onFix(Position p) {
    final here = LatLng(p.latitude, p.longitude);
    setState(() {
      me = here;
      if (p.heading > 0) heading = p.heading;
      problem = null;
    });
    if (follow) {
      try {
        map.move(here, map.camera.zoom < 15 ? 17 : map.camera.zoom);
      } catch (_) {}
    }
    // A new road when there is none, when the driver is 60 m off it, or every 2 minutes (traffic, closures).
    final off = road == null ? double.infinity : GeoService.offRoute(here, road!.line);
    if (road == null || off > 60 || DateTime.now().difference(routedAt).inMinutes >= 2) _route(here);
    _advanceStep(here);
  }

  Future<void> _route(LatLng from) async {
    if (routing) return;
    routing = true;
    final r = await GeoService.route(from, widget.to, steps: true);
    routing = false;
    if (!mounted) return;
    setState(() {
      routedAt = DateTime.now();
      if (r != null) {
        road = r;
        stepIndex = r.steps.length > 1 ? 1 : 0; // step 0 is "head off"
      } else {
        problem = 'Could not find the road right now. Keep going; it tries again.';
      }
    });
  }

  /// Move on to the next instruction once the driver has passed the current turn.
  void _advanceStep(LatLng here) {
    final steps = road?.steps ?? const [];
    while (stepIndex < steps.length - 1 && GeoService.metresBetween(here, steps[stepIndex].at) < 25) {
      stepIndex++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = road?.steps ?? const <GeoStep>[];
    final next = stepIndex < steps.length ? steps[stepIndex] : null;
    final toNext = (me != null && next != null) ? GeoService.metresBetween(me!, next.at) : null;
    final left = me == null ? null : GeoService.metresBetween(me!, widget.to);
    final arrived = left != null && left < 40;
    // Road still ahead, and the time for it at the router's speed.
    final roadLeft = road == null || me == null ? left : GeoService.remainingMetres(me!, road!.line);
    final minsLeft = road == null || roadLeft == null ? null : (road!.minutes * roadLeft / (road!.km * 1000 + 1)).ceil().clamp(1, 600);
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: widget.to,
            initialZoom: 16,
            onPositionChanged: (_, byUser) {
              if (byUser && follow) setState(() => follow = false); // the driver looks around; stop following until "Recentre"
            },
          ),
          children: [
            const GeoTileLayer(),
            if (road != null) PolylineLayer(polylines: [Polyline(points: road!.line, strokeWidth: 7, color: const Color(0xFF1A73E8))]),
            MarkerLayer(markers: [
              Marker(point: widget.to, width: 44, height: 44, alignment: Alignment.topCenter, child: const Icon(Icons.place, color: Colors.red, size: 44)),
              if (me != null)
                Marker(
                  point: me!,
                  width: 40,
                  height: 40,
                  child: Transform.rotate(
                    angle: heading * 3.14159265 / 180,
                    child: Icon(Icons.navigation, color: widget.color, size: 40),
                  ),
                ),
            ]),
            const GeoAttribution(),
          ],
        ),
        // Next turn, at the top.
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              color: widget.color,
              borderRadius: BorderRadius.circular(14),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(_icon(next?.text ?? ''), color: Colors.white, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      if (toNext != null && !arrived)
                        Text(GeoService.distance(toNext), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      Text(
                        arrived ? 'You have arrived: ${widget.toName}' : problem ?? next?.text ?? 'Finding the road…',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
        // Distance and time left, and the buttons, at the bottom.
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                borderRadius: BorderRadius.circular(14),
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('${widget.purpose}: ${widget.toName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(roadLeft == null ? 'Waiting for GPS…' : '${GeoService.distance(roadLeft)}${minsLeft == null ? '' : ' · about $minsLeft min'}'),
                      ]),
                    ),
                    if (!follow)
                      IconButton(
                        tooltip: 'Recentre',
                        icon: const Icon(Icons.my_location),
                        onPressed: () {
                          setState(() => follow = true);
                          if (me != null) map.move(me!, 17);
                        },
                      ),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(arrived ? 'Done' : 'Close')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  IconData _icon(String text) {
    final t = text.toLowerCase();
    if (t.contains('arrived')) return Icons.flag;
    if (t.contains('roundabout')) return Icons.roundabout_left;
    if (t.contains('u-turn') || t.contains('uturn')) return Icons.u_turn_left;
    if (t.contains('left')) return t.contains('slight') ? Icons.turn_slight_left : Icons.turn_left;
    if (t.contains('right')) return t.contains('slight') ? Icons.turn_slight_right : Icons.turn_right;
    return Icons.straight;
  }
}
