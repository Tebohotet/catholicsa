import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'config.dart';
import 'geo_math.dart';
import 'models.dart';
import 'polyline.dart';

/// Roads and places: Geoapify when a key is configured, otherwise the free OSRM and Photon servers.
/// Every call returns null or an empty list on no signal, so screens can still show the pins.
class GeoService {
  GeoService._();
  static final _client = http.Client();

  /// The road from [from] to [to] by car. [steps]: also the turns, for turn-by-turn.
  static Future<GeoRoute?> route(LatLng from, LatLng to, {bool steps = false}) =>
      GeoMaps.hasKey ? _geoapifyRoute(from, to, steps) : _osrmRoute(from, to, steps);

  /// Places matching [q], near [near] first, limited to the configured country.
  static Future<List<GeoPlace>> search(String q, {LatLng? near, int limit = 8}) async {
    final text = q.trim();
    if (text.length < 3) return const [];
    if (!GeoMaps.hasKey) return _photonSearch(text, near, limit);
    // Geoapify's address search does not find "school" or "clinic" by type, so a type word also asks the
    // places search near the person ("Weston school" = schools named Weston). Both run at once.
    final kind = _category(text);
    final results = await Future.wait([
      _geoapifySearch(text, near, limit),
      if (kind != null) _geoapifyPlaces(kind.$1, kind.$2, near, limit),
    ]);
    final seen = <String>{};
    final merged = [
      for (final p in [...results.skip(1).expand((r) => r), ...results.first])
        if (seen.add('${p.name.toLowerCase()}|${p.lat.toStringAsFixed(4)}')) p,
    ];
    // Nothing at all: one try on the free OpenStreetMap search, which knows more small places by name.
    if (merged.isEmpty) return _photonSearch(text, near, limit);
    return merged.take(limit + 4).toList();
  }

  /// Words people type for a kind of place → Geoapify place categories.
  static const _kinds = <String, String>{
    'school': 'education.school',
    'college': 'education.college,education.university',
    'university': 'education.university',
    'creche': 'childcare',
    'hospital': 'healthcare.hospital',
    'clinic': 'healthcare.clinic_or_praxis',
    'doctor': 'healthcare.clinic_or_praxis',
    'pharmacy': 'healthcare.pharmacy,commercial.health_and_beauty.pharmacy',
    'chemist': 'healthcare.pharmacy,commercial.health_and_beauty.pharmacy',
    'supermarket': 'commercial.supermarket',
    'shop': 'commercial.supermarket,commercial.convenience',
    'spaza': 'commercial.convenience',
    'mall': 'commercial.shopping_mall',
    'garage': 'commercial.gas',
    'petrol': 'commercial.gas',
    'fuel': 'commercial.gas',
    'restaurant': 'catering.restaurant',
    'takeaway': 'catering.fast_food',
    'food': 'catering.fast_food,catering.restaurant',
    'church': 'religion.place_of_worship',
    'mosque': 'religion.place_of_worship',
    'police': 'service.police',
    'bank': 'service.financial.bank',
    'atm': 'service.financial.atm',
    'hotel': 'accommodation.hotel',
    'station': 'public_transport',
  };

  /// The place categories for a type word in [text], and the rest of the text as a name (may be empty).
  static (String, String)? _category(String text) {
    final words = text.toLowerCase().split(RegExp(r'\s+'));
    for (final w in words) {
      final key = _kinds.keys.firstWhere((k) => w == k || w == '${k}s' || (k.length > 4 && w.startsWith(k)), orElse: () => '');
      if (key.isNotEmpty) return (_kinds[key]!, words.where((x) => x != w).join(' ').trim());
    }
    return null;
  }

  static Future<List<GeoPlace>> _geoapifyPlaces(String categories, String name, LatLng? near, int limit) async {
    final url = Uri.https('api.geoapify.com', '/v2/places', {
      'categories': categories,
      // Within 30 km of the person, nearest first; without a position, anywhere in the country.
      'filter': near != null ? 'circle:${near.longitude},${near.latitude},30000' : 'countrycode:${GeoMaps.country.isEmpty ? 'za' : GeoMaps.country}',
      if (near != null) 'bias': 'proximity:${near.longitude},${near.latitude}',
      if (name.isNotEmpty) 'name': name,
      'limit': '$limit',
      'lang': 'en',
      'apiKey': GeoMaps.apiKey,
    });
    final body = await _getJson(url);
    return [
      for (final f in (body?['features'] as List?) ?? const [])
        if (((f as Map)['properties'] as Map?)?['lat'] is num)
          GeoPlace(
            ((f['properties'] as Map)['lat'] as num).toDouble(),
            ((f['properties'] as Map)['lon'] as num).toDouble(),
            _name(((f['properties'] as Map)).cast<String, dynamic>()),
          ),
    ];
  }

  /// The street address at a point (for "My location" or a spot tapped on the map).
  static Future<String?> addressAt(LatLng p) => GeoMaps.hasKey ? _geoapifyReverse(p) : _photonReverse(p);

  // Distances, here too so callers need one name.
  static double metresBetween(LatLng a, LatLng b) => GeoMath.metresBetween(a, b);
  static double offRoute(LatLng p, List<LatLng> line) => GeoMath.offRoute(p, line);
  static double remainingMetres(LatLng p, List<LatLng> line) => GeoMath.remainingMetres(p, line);
  static String distance(double metres) => GeoMath.distance(metres);

  /* ---------------- Geoapify ---------------- */

  static Future<GeoRoute?> _geoapifyRoute(LatLng from, LatLng to, bool steps) async {
    final url = Uri.https('api.geoapify.com', '/v1/routing', {
      'waypoints': '${from.latitude},${from.longitude}|${to.latitude},${to.longitude}',
      'mode': 'drive',
      if (steps) 'details': 'instruction_details',
      'apiKey': GeoMaps.apiKey,
    });
    final body = await _getJson(url);
    final features = body?['features'] as List?;
    if (features == null || features.isEmpty) return null;
    final f = (features.first as Map).cast<String, dynamic>();
    final props = (f['properties'] as Map).cast<String, dynamic>();
    // GeoJSON: a MultiLineString (one line per leg) of [lon, lat] points.
    final geom = (f['geometry'] as Map).cast<String, dynamic>();
    final legsCoords = geom['type'] == 'LineString' ? [geom['coordinates'] as List] : (geom['coordinates'] as List).cast<List>();
    final legLines = [
      for (final leg in legsCoords) [for (final c in leg) LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble())],
    ];
    final list = <GeoStep>[];
    final legs = (props['legs'] as List?) ?? const [];
    for (var li = 0; li < legs.length && li < legLines.length; li++) {
      for (final s in (((legs[li] as Map)['steps'] as List?) ?? const [])) {
        final m = (s as Map).cast<String, dynamic>();
        final idx = ((m['from_index'] as num?) ?? 0).toInt().clamp(0, legLines[li].length - 1);
        final text = ((m['instruction'] as Map?)?['text'] as String?) ?? '';
        list.add(GeoStep(text, ((m['distance'] as num?) ?? 0).toDouble(), legLines[li][idx]));
      }
    }
    return GeoRoute(
      [for (final l in legLines) ...l],
      ((props['distance'] as num?) ?? 0) / 1000,
      ((props['time'] as num?) ?? 0) / 60,
      list,
    );
  }

  static Future<List<GeoPlace>> _geoapifySearch(String text, LatLng? near, int limit) async {
    final url = Uri.https('api.geoapify.com', '/v1/geocode/autocomplete', {
      'text': text,
      'format': 'json',
      'limit': '$limit',
      'lang': 'en',
      if (GeoMaps.country.isNotEmpty) 'filter': 'countrycode:${GeoMaps.country}',
      if (near != null) 'bias': 'proximity:${near.longitude},${near.latitude}',
      'apiKey': GeoMaps.apiKey,
    });
    final body = await _getJson(url);
    return [
      for (final r in (body?['results'] as List?) ?? const [])
        if ((r as Map)['lat'] is num && r['lon'] is num)
          GeoPlace((r['lat'] as num).toDouble(), (r['lon'] as num).toDouble(), _name(r.cast<String, dynamic>())),
    ];
  }

  static Future<String?> _geoapifyReverse(LatLng p) async {
    final url = Uri.https('api.geoapify.com', '/v1/geocode/reverse', {
      'lat': '${p.latitude}',
      'lon': '${p.longitude}',
      'format': 'json',
      'lang': 'en',
      'apiKey': GeoMaps.apiKey,
    });
    final results = (await _getJson(url))?['results'] as List?;
    if (results == null || results.isEmpty) return null;
    return _name((results.first as Map).cast<String, dynamic>());
  }

  /// "Shoprite, Main Road, Vredenburg" from a Geoapify result.
  static String _name(Map<String, dynamic> r) {
    final parts = <String>[
      if (r['name'] is String) r['name'] as String,
      if (r['address_line1'] is String && r['address_line1'] != r['name']) r['address_line1'] as String,
      if (r['city'] is String) r['city'] as String,
    ];
    if (parts.isNotEmpty) return parts.toSet().join(', ');
    return (r['formatted'] as String?) ?? 'Pinned spot';
  }

  /* ---------------- Free development services ---------------- */

  static Future<GeoRoute?> _osrmRoute(LatLng from, LatLng to, bool steps) async {
    final url = Uri.parse('${GeoMaps.osrmUrl}/route/v1/driving/${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=polyline&steps=$steps');
    final body = await _getJson(url);
    final routes = body?['routes'] as List?;
    if (body?['code'] != 'Ok' || routes == null || routes.isEmpty) return null;
    final r = (routes.first as Map).cast<String, dynamic>();
    final list = <GeoStep>[];
    for (final leg in (r['legs'] as List? ?? [])) {
      for (final s in ((leg as Map)['steps'] as List? ?? [])) {
        final m = (s as Map).cast<String, dynamic>();
        final loc = (m['maneuver']['location'] as List).cast<num>();
        list.add(GeoStep(_osrmSay(m), (m['distance'] as num).toDouble(), LatLng(loc[1].toDouble(), loc[0].toDouble())));
      }
    }
    return GeoRoute(decodePolyline(r['geometry'] as String), (r['distance'] as num) / 1000, (r['duration'] as num) / 60, list);
  }

  static Future<List<GeoPlace>> _photonSearch(String q, LatLng? near, int limit) async {
    final url = Uri.parse('${GeoMaps.photonUrl}/api/').replace(queryParameters: {
      'q': q,
      'limit': '$limit',
      'lang': 'en',
      if (GeoMaps.country == 'za') 'bbox': '16.3,-35.0,33.0,-22.0',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    });
    final body = await _getJson(url);
    return [for (final f in (body?['features'] as List?) ?? const []) _photonPlace(f as Map)];
  }

  static Future<String?> _photonReverse(LatLng p) async {
    final url = Uri.parse('${GeoMaps.photonUrl}/reverse').replace(queryParameters: {'lat': '${p.latitude}', 'lon': '${p.longitude}', 'lang': 'en'});
    final features = (await _getJson(url))?['features'] as List?;
    if (features == null || features.isEmpty) return null;
    return _photonPlace(features.first as Map).name;
  }

  static GeoPlace _photonPlace(Map f) {
    final p = (f['properties'] as Map).cast<String, dynamic>();
    final c = ((f['geometry'] as Map)['coordinates'] as List).cast<num>();
    final street = [p['housenumber'], p['street']].whereType<String>().join(' ');
    final parts = <String>[
      if (p['name'] is String && p['name'] != p['street']) p['name'] as String,
      if (street.isNotEmpty) street,
      if (p['district'] is String) p['district'] as String,
      if (p['city'] is String) p['city'] as String else if (p['town'] is String) p['town'] as String,
    ];
    return GeoPlace(c[1].toDouble(), c[0].toDouble(), parts.isEmpty ? 'Pinned spot' : parts.toSet().join(', '));
  }

  /// "Turn left onto Main Road" from an OSRM step.
  static String _osrmSay(Map<String, dynamic> s) {
    final m = (s['maneuver'] as Map).cast<String, dynamic>();
    final type = m['type'] as String? ?? '';
    final mod = (m['modifier'] as String? ?? '').replaceAll('slight ', 'slightly ');
    final road = (s['name'] as String? ?? '').isEmpty ? '' : ' onto ${s['name']}';
    return switch (type) {
      'depart' => 'Head off${road.replaceFirst(' onto', ' on')}',
      'arrive' => 'You have arrived',
      'roundabout' || 'rotary' => 'At the roundabout take exit ${m['exit'] ?? ''}$road',
      'merge' => 'Merge$road',
      'fork' => 'Keep $mod$road',
      'end of road' => 'At the end of the road turn $mod$road',
      'continue' || 'new name' => mod == 'straight' || mod.isEmpty ? 'Continue straight$road' : 'Continue $mod$road',
      _ => mod == 'straight' ? 'Go straight$road' : mod.isEmpty ? 'Continue$road' : 'Turn $mod$road',
    };
  }

  static Future<Map<String, dynamic>?> _getJson(Uri url) async {
    try {
      final res = await _client.get(url).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      return (jsonDecode(res.body) as Map).cast<String, dynamic>();
    } catch (_) {
      return null; // no signal or the service is busy
    }
  }
}
