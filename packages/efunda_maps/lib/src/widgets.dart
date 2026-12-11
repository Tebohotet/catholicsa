import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'config.dart';

/// The map pictures, from Geoapify (or OpenStreetMap without a key). Use it instead of a TileLayer.
class GeoTileLayer extends StatelessWidget {
  const GeoTileLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: GeoMaps.tileUrl(),
      userAgentPackageName: GeoMaps.userAgent,
      // Sharp '@2x' pictures on high-density phone screens (same credit cost on Geoapify).
      retinaMode: GeoMaps.hasKey && RetinaMode.isHighDensity(context),
      maxZoom: 20,
      maxNativeZoom: GeoMaps.hasKey ? 20 : 19,
    );
  }
}

/// The credits every map must show. Put it last in the FlutterMap children.
class GeoAttribution extends StatelessWidget {
  const GeoAttribution({super.key});

  @override
  Widget build(BuildContext context) => RichAttributionWidget(
        alignment: AttributionAlignment.bottomLeft,
        attributions: [for (final a in GeoMaps.attributions) TextSourceAttribution(a)],
      );
}

/// A pin on a [GeoMap].
class GeoPin {
  final LatLng point;
  final String label;
  final IconData icon;
  final Color color;
  const GeoPin(this.point, this.label, {this.icon = Icons.place, this.color = Colors.red});
}

/// A ready map: pins, an optional road line, zoomed to show them all. Tapping the map gives the point.
class GeoMap extends StatelessWidget {
  final List<GeoPin> pins;
  final List<LatLng>? route;
  final Color routeColor;
  final double? height;
  final void Function(LatLng point)? onTap;
  final MapController? controller;
  /// Where to look when there are no pins (default: middle of South Africa).
  final LatLng fallbackCenter;

  const GeoMap({
    super.key,
    required this.pins,
    this.route,
    this.routeColor = const Color(0xFF1A73E8),
    this.height,
    this.onTap,
    this.controller,
    this.fallbackCenter = const LatLng(-30.5595, 22.9375),
  });

  @override
  Widget build(BuildContext context) {
    final points = [for (final p in pins) p.point, ...?route];
    final MapOptions options;
    if (points.length >= 2) {
      options = MapOptions(
        initialCameraFit: CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(40), maxZoom: 17),
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      );
    } else {
      options = MapOptions(
        initialCenter: points.isEmpty ? fallbackCenter : points.first,
        initialZoom: points.isEmpty ? 5 : 15,
        onTap: onTap == null ? null : (_, p) => onTap!(p),
      );
    }
    final map = FlutterMap(
      // A new set of pins or a new road re-fits the view.
      key: ValueKey('${pins.map((p) => '${p.point.latitude.toStringAsFixed(4)},${p.point.longitude.toStringAsFixed(4)}').join('|')}#${route?.length ?? 0}'),
      mapController: controller,
      options: options,
      children: [
        const GeoTileLayer(),
        if (route != null && route!.length > 1) PolylineLayer(polylines: [Polyline(points: route!, strokeWidth: 5, color: routeColor)]),
        MarkerLayer(markers: [
          for (final p in pins)
            Marker(
              point: p.point,
              width: 40,
              height: 40,
              alignment: Alignment.topCenter,
              child: Tooltip(message: p.label, child: Icon(p.icon, color: p.color, size: 36)),
            ),
        ]),
        const GeoAttribution(),
      ],
    );
    return height == null ? map : SizedBox(height: height, child: map);
  }
}
