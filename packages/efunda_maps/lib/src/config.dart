/// Where the map pictures, roads and places come from.
///
/// With a Geoapify key: Geoapify for everything (allowed in live apps, free up to 3,000 credits a day).
/// Without one: the free OpenStreetMap tile server, the public OSRM router and Photon. Those are for development
/// only; their rules do not allow live traffic.
class GeoMaps {
  GeoMaps._();

  static String _apiKey = '';
  static String _style = 'osm-bright';
  static String _userAgent = 'za.co.efundasa.maps';
  static String _country = 'za';

  /// [apiKey]: the Geoapify key (empty = free development services).
  /// [style]: a Geoapify map style, e.g. osm-bright, osm-carto, positron, dark-matter.
  /// [userAgent]: your app id, sent with map picture requests.
  /// [country]: ISO country code that place search is limited to ('' = the whole world).
  static void configure({required String apiKey, String style = 'osm-bright', String? userAgent, String country = 'za'}) {
    _apiKey = apiKey.trim();
    _style = style;
    if (userAgent != null) _userAgent = userAgent;
    _country = country.toLowerCase();
  }

  static bool get hasKey => _apiKey.isNotEmpty;
  static String get apiKey => _apiKey;
  static String get style => _style;
  static String get userAgent => _userAgent;
  static String get country => _country;

  /// Map pictures. {r} becomes '@2x' on high-density screens (TileLayer retinaMode).
  static String tileUrl() => hasKey
      ? 'https://maps.geoapify.com/v1/tile/$_style/{z}/{x}/{y}{r}.png?apiKey=$_apiKey'
      : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// The credits the map must show (Geoapify asks for its name on the free plan).
  static List<String> get attributions => hasKey
      ? ['Powered by Geoapify', if (_style != 'osm-carto') '© OpenMapTiles', '© OpenStreetMap contributors']
      : ['© OpenStreetMap contributors'];

  /// Free development services, used only when there is no key.
  static const osrmUrl = String.fromEnvironment('OSRM_URL', defaultValue: 'https://router.project-osrm.org');
  static const photonUrl = String.fromEnvironment('PHOTON_URL', defaultValue: 'https://photon.komoot.io');
}
