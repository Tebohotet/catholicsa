import 'package:latlong2/latlong.dart';

/// A place on the map with a name people recognise.
class GeoPlace {
  final double lat, lng;
  final String name;
  const GeoPlace(this.lat, this.lng, this.name);
  LatLng get point => LatLng(lat, lng);
  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'name': name};

  /// From a map with lat, lng (or lon) and name; null when the numbers are missing.
  static GeoPlace? fromMap(Object? m) {
    if (m is! Map) return null;
    final lat = m['lat'], lng = m['lng'] ?? m['lon'];
    if (lat is! num || lng is! num) return null;
    return GeoPlace(lat.toDouble(), lng.toDouble(), '${m['name'] ?? ''}');
  }

  @override
  String toString() => '$name ($lat, $lng)';
}

/// One instruction on the way ("Turn left onto Main Road"), at the point where it happens.
class GeoStep {
  final String text;
  final double metres;
  final LatLng at;
  const GeoStep(this.text, this.metres, this.at);
}

/// A road route: the line to draw, its length and time, and (when asked for) the turns.
class GeoRoute {
  final List<LatLng> line;
  final double km, minutes;
  final List<GeoStep> steps;
  const GeoRoute(this.line, this.km, this.minutes, this.steps);
}
