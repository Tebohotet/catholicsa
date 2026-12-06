import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// A small, self-contained "tap to set/confirm the pin" map control.
///
/// Deliberately knows nothing about churches, parishes, rides, or any
/// other app-specific model - it only ever deals in a plain lat/lng
/// pair, so this one file can be copied as-is into another Flutter
/// project (e.g. Ilapha, which needs the same "let someone see and
/// correct a GPS point on a map" problem solved) without dragging
/// along any CatholicSA-specific code or Firestore's GeoPoint type.
///
/// Built in response to a real report: an admin tapped "I'm here now -
/// use this location" while not actually standing at the church (or
/// with a weak GPS fix indoors), the point was saved with no way to
/// notice anything was wrong, and a visitor's "Get Directions" then
/// took them somewhere else entirely (a different building down the
/// road, in one real case). This widget is the fix - showing the
/// captured point on an actual map, right in the same dialog, where a
/// wrong location is obvious at a glance, with a tap anywhere on the
/// map to move the pin and correct it before saving.
class LocationPickerMap extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  final void Function(double lat, double lng) onChanged;
  final double height;

  const LocationPickerMap({
    super.key,
    this.initialLat,
    this.initialLng,
    required this.onChanged,
    this.height = 180,
  });

  @override
  State<LocationPickerMap> createState() => _LocationPickerMapState();
}

class _LocationPickerMapState extends State<LocationPickerMap> {
  final _mapController = MapController();
  LatLng? _point;

  @override
  void initState() {
    super.initState();
    _point = (widget.initialLat != null && widget.initialLng != null)
        ? LatLng(widget.initialLat!, widget.initialLng!)
        : null;
  }

  @override
  void didUpdateWidget(covariant LocationPickerMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Lets a parent's own "I'm here now" GPS button (which doesn't go
    // through this widget's own onTap) move the pin shown here too -
    // e.g. church_form_dialogs.dart passes the fresh coordinates
    // straight back in as initialLat/initialLng once Geolocator
    // returns, and this widget picks that up and re-centres.
    if (widget.initialLat != oldWidget.initialLat || widget.initialLng != oldWidget.initialLng) {
      final newPoint = (widget.initialLat != null && widget.initialLng != null)
          ? LatLng(widget.initialLat!, widget.initialLng!)
          : null;
      if (newPoint != null) {
        setState(() => _point = newPoint);
        _mapController.move(newPoint, 16);
      }
    }
  }

  void _setPoint(LatLng p) {
    setState(() => _point = p);
    widget.onChanged(p.latitude, p.longitude);
  }

  @override
  Widget build(BuildContext context) {
    // Default to roughly the centre of South Africa so the map isn't
    // sitting on "null island" (0,0, out in the ocean) before any
    // point has been set yet.
    final center = _point ?? const LatLng(-30.5595, 22.9375);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: _point != null ? 16 : 5,
                    onTap: (_, latlng) => _setPoint(latlng),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'co.za.catholicsa',
                    ),
                    if (_point != null)
                      MarkerLayer(markers: [
                        Marker(
                          point: _point!,
                          width: 36,
                          height: 36,
                          child: const Icon(Icons.location_on, color: Colors.redAccent, size: 36),
                        ),
                      ]),
                  ],
                ),
                if (_point == null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.35),
                        alignment: Alignment.center,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'Tap anywhere on the map to set the location',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _point != null
              ? 'Pin at ${_point!.latitude.toStringAsFixed(5)}, ${_point!.longitude.toStringAsFixed(5)} - tap the map to move it.'
              : 'No location set yet.',
          style: const TextStyle(fontSize: 11, color: Colors.black45),
        ),
      ],
    );
  }
}
