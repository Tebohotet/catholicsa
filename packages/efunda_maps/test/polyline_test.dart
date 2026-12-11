import 'package:efunda_maps/efunda_maps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('decodes the standard Google example', () {
    final p = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(p.length, 3);
    expect(p[0].latitude, closeTo(38.5, 1e-5));
    expect(p[0].longitude, closeTo(-120.2, 1e-5));
    expect(p[2].latitude, closeTo(43.252, 1e-5));
    expect(p[2].longitude, closeTo(-126.453, 1e-5));
  });

  test('encode and decode give the same points back', () {
    const pts = [LatLng(-32.9066, 17.9917), LatLng(-33.0115, 17.9442), LatLng(-32.9, 18.0)];
    final back = decodePolyline(encodePolyline(pts));
    for (var i = 0; i < pts.length; i++) {
      expect(back[i].latitude, closeTo(pts[i].latitude, 1e-5));
      expect(back[i].longitude, closeTo(pts[i].longitude, 1e-5));
    }
  });

  test('distances read well', () {
    expect(GeoMath.distance(347), '350 m');
    expect(GeoMath.distance(4249), '4.2 km');
    expect(GeoMath.distance(23600), '24 km');
  });
}
