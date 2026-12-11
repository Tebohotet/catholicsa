/// Reusable maps for eFundaSA apps.
///
/// 1. Once at start-up: `GeoMaps.configure(apiKey: const String.fromEnvironment('GEOAPIFY_KEY'), userAgent: 'za.co.myapp')`.
/// 2. In a FlutterMap: `GeoTileLayer()` instead of a TileLayer, and `GeoAttribution()` last.
/// 3. Roads and places: `GeoService.route(from, to)`, `GeoService.search('Shoprite')`, `GeoService.addressAt(point)`.
/// 4. Drivers: `TurnByTurnScreen(to: point, toName: 'Pickup', purpose: 'Pickup')`.
///
/// Without a key everything still works on the free OpenStreetMap services (fine for development only).
library efunda_maps;

export 'src/config.dart';
export 'src/models.dart';
export 'src/polyline.dart';
export 'src/geo_math.dart';
export 'src/geo_service.dart';
export 'src/widgets.dart';
export 'src/turn_by_turn.dart';
