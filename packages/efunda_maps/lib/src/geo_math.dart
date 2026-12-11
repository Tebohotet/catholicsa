import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Distances on the map.
class GeoMath {
  GeoMath._();

  /// Metres between two points.
  static double metresBetween(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b);

  /// "350 m" or "4.2 km".
  static String distance(double metres) =>
      metres < 1000 ? '${(metres / 10).round() * 10} m' : '${(metres / 1000).toStringAsFixed(metres < 10000 ? 1 : 0)} km';

  /// How far [p] is from the nearest point of [line] (metres), to tell when a driver left the route.
  static double offRoute(LatLng p, List<LatLng> line) {
    if (line.isEmpty) return double.infinity;
    if (line.length == 1) return metresBetween(p, line.first);
    var best = double.infinity;
    for (var i = 0; i + 1 < line.length; i++) {
      best = math.min(best, _toSegment(p, line[i], line[i + 1]));
    }
    return best;
  }

  /// Metres of road still ahead of [p] along [line].
  static double remainingMetres(LatLng p, List<LatLng> line) {
    if (line.length < 2) return line.isEmpty ? 0 : metresBetween(p, line.first);
    var nearest = 0;
    var best = double.infinity;
    for (var i = 0; i + 1 < line.length; i++) {
      final d = _toSegment(p, line[i], line[i + 1]);
      if (d < best) {
        best = d;
        nearest = i;
      }
    }
    var total = metresBetween(p, line[nearest + 1]);
    for (var i = nearest + 1; i + 1 < line.length; i++) {
      total += metresBetween(line[i], line[i + 1]);
    }
    return total;
  }

  static double _toSegment(LatLng p, LatLng a, LatLng b) {
    // A flat projection is accurate enough over a few hundred metres.
    final k = math.cos(p.latitude * math.pi / 180) * 111320;
    double x(LatLng q) => q.longitude * k;
    double y(LatLng q) => q.latitude * 110540;
    final dx = x(b) - x(a), dy = y(b) - y(a);
    final len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (((x(p) - x(a)) * dx + (y(p) - y(a)) * dy) / len).clamp(0.0, 1.0);
    final cx = x(a) + t * dx, cy = y(a) + t * dy;
    return math.sqrt(math.pow(x(p) - cx, 2) + math.pow(y(p) - cy, 2));
  }
}
