import 'package:latlong2/latlong.dart';

/// Google-style encoded polyline (precision 5), as OSRM and the Ilapha server send route lines.
List<LatLng> decodePolyline(String s) {
  final out = <LatLng>[];
  var i = 0, lat = 0, lng = 0;
  while (i < s.length) {
    for (var axis = 0; axis < 2; axis++) {
      var shift = 0, result = 0, b = 0;
      do {
        b = s.codeUnitAt(i++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20 && i < s.length);
      // No '~' here: on the web Dart's bitwise NOT gives an unsigned 32-bit number, which put points
      // at the other end of the world. This arithmetic is the same on every platform.
      final d = (result & 1) != 0 ? -((result >> 1) + 1) : result >> 1;
      if (axis == 0) {
        lat += d;
      } else {
        lng += d;
      }
    }
    out.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return out;
}

/// The opposite of [decodePolyline]: a short string to store a route line in a database.
String encodePolyline(List<LatLng> points) {
  final b = StringBuffer();
  var lastLat = 0, lastLng = 0;
  void put(int v) {
    var x = v < 0 ? -2 * v - 1 : 2 * v; // zig-zag without '~' (see decodePolyline)
    while (x >= 0x20) {
      b.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    b.writeCharCode(x + 63);
  }

  for (final p in points) {
    final lat = (p.latitude * 1e5).round(), lng = (p.longitude * 1e5).round();
    put(lat - lastLat);
    put(lng - lastLng);
    lastLat = lat;
    lastLng = lng;
  }
  return b.toString();
}
