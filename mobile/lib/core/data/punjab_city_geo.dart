import 'dart:math' as math;

import 'punjab_city_geo_data.dart';

/// A rectangular Overpass search window (south, west, north, east).
/// This is a search area, NOT an administrative boundary.
class GeoBounds {
  const GeoBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  /// Overpass bbox order: south,west,north,east.
  String get overpass => '$south,$west,$north,$east';

  bool get isValid =>
      south < north &&
      west < east &&
      south >= -90 &&
      north <= 90 &&
      west >= -180 &&
      east <= 180;

  bool contains(double lat, double lng) =>
      lat >= south && lat <= north && lng >= west && lng <= east;
}

/// How the dataset city was matched to its GeoNames record.
enum CityGeoMatch { exact, exactDisambiguated, alias, variant, override, legacyRepo }

/// How the search window was produced.
enum CityGeoBoundsMethod { populationTier, legacyCurated }

class CityGeo {
  const CityGeo({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.bounds,
    required this.geonamesId,
    required this.matchedName,
    required this.match,
    required this.boundsMethod,
    required this.source,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final GeoBounds bounds;
  final int? geonamesId;
  final String matchedName;
  final CityGeoMatch match;
  final CityGeoBoundsMethod boundsMethod;
  final String source;
}

/// Lookup over the generated geographic dataset.
class PunjabCityGeo {
  PunjabCityGeo._();

  static String _key(String s) => s.trim().toLowerCase();

  static final Map<String, CityGeo> _byName = {
    for (final c in kPunjabCityGeo) _key(c.name): c,
  };
  static final Map<String, CityGeo> _byId = {
    for (final c in kPunjabCityGeo) c.id: c,
  };

  static List<CityGeo> get all => kPunjabCityGeo;
  static List<String> get unresolvedIds => kUnresolvedCityIds;

  static CityGeo? forName(String name) => _byName[_key(name)];
  static CityGeo? forId(String id) => _byId[id];

  /// Nearest dataset city centre to a point (used only for display hints).
  static CityGeo? nearest(double lat, double lng) {
    CityGeo? best;
    var bestKm = double.infinity;
    for (final c in kPunjabCityGeo) {
      final km = GeoMath.distanceKm(lat, lng, c.latitude, c.longitude);
      if (km < bestKm) {
        bestKm = km;
        best = c;
      }
    }
    return best;
  }
}

class GeoMath {
  GeoMath._();

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const radius = 6371.0;
    const radians = math.pi / 180;
    final dLat = (lat2 - lat1) * radians;
    final dLon = (lon2 - lon1) * radians;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * radians) *
            math.cos(lat2 * radians) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * radius * math.asin(math.min(1, math.sqrt(h)));
  }
}
