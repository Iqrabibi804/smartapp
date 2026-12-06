import '../../../core/data/punjab_city_geo.dart';
import '../models/place_model.dart';
import 'facility_cache.dart';
import 'facility_search_result.dart';
import 'overpass_client.dart';

/// Pure-Dart search logic (no Flutter/Dio/Hive imports) so it can be unit
/// tested. [OsmFacilitiesService] wires it to Dio and OfflineCache.
///
/// OSM is map data, not live operating status.
class OsmFacilityEngine {
  OsmFacilityEngine({required this.client, required this.cache});

  final OverpassClient client;
  final FacilityCacheStore cache;

  static const defaultEndpoints = <String>[
    // Private.coffee now operates the former Kumi instance.
    'https://overpass.private.coffee/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
    'https://overpass-api.de/api/interpreter',
  ];

  static const cityCacheTtl = Duration(hours: 12);
  static const nearbyCacheTtl = Duration(hours: 6);

  // Include common equivalent OSM tags rather than relying on one narrow tag.
  static const filters = <String, List<String>>{
    'Hospitals': [
      'nwr["amenity"~"^(hospital|clinic|doctors)\$"]',
      'nwr["healthcare"~"^(hospital|clinic)\$"]',
    ],
    'Pharmacies': [
      'nwr["amenity"="pharmacy"]',
      'nwr["shop"="chemist"]',
    ],
    'Petrol pumps': ['nwr["amenity"="fuel"]'],
    'ATMs': ['nwr["amenity"="atm"]'],
    'Police': ['nwr["amenity"="police"]'],
    'Parks': ['nwr["leisure"="park"]'],
    'Parking': ['nwr["amenity"="parking"]'],
    'Restaurants': ['nwr["amenity"~"^(restaurant|fast_food|cafe)\$"]'],
    'Washrooms': ['nwr["amenity"="toilets"]'],
    'Drinking water': ['nwr["amenity"="drinking_water"]'],
  };

  static String cityQuery(GeoBounds bounds, String category) {
    final f = filters[category]!;
    return '[out:json][timeout:35];'
        '(${f.map((x) => '$x(${bounds.overpass});').join()}'
        ');out center tags;';
  }

  static String nearbyQuery(
      double lat, double lng, double radiusKm, String category) {
    final f = filters[category]!;
    final meters = (radiusKm * 1000).round();
    return '[out:json][timeout:35];'
        '(${f.map((x) => '$x(around:$meters,$lat,$lng);').join()}'
        ');out center tags;';
  }

  /// Cache key kept compatible with the previous implementation for cities.
  static String cityCacheKey(String city, String category) =>
      'osm:facilities:$city:$category';

  /// Coordinates rounded to ~1 km so small GPS drift still hits the cache.
  static String nearbyCacheKey(
          double lat, double lng, String category, double radiusKm) =>
      'osm:nearby:${lat.toStringAsFixed(2)}:${lng.toStringAsFixed(2)}:$category:$radiusKm';

  /// Search inside the selected city's own search window. Never uses GPS.
  Future<FacilitySearchResult> searchCity(String city, String category) async {
    if (!filters.containsKey(category)) {
      return const FacilitySearchResult(
        scope: FacilitySearchScope.city,
        status: FacilitySearchStatus.unsupportedCategory,
      );
    }
    final geo = PunjabCityGeo.forName(city);
    if (geo == null || !geo.bounds.isValid) {
      return const FacilitySearchResult(
        scope: FacilitySearchScope.city,
        status: FacilitySearchStatus.cityGeoUnavailable,
      );
    }
    return _run(
      scope: FacilitySearchScope.city,
      query: cityQuery(geo.bounds, category),
      cacheKey: cityCacheKey(geo.name, category),
      label: geo.name,
      category: category,
      cacheTtl: cityCacheTtl,
    );
  }

  /// Search around a GPS point. Never falls back to a city search.
  Future<FacilitySearchResult> searchNearby(
    double latitude,
    double longitude,
    String category, {
    double radiusKm = 80,
  }) async {
    if (!filters.containsKey(category)) {
      return const FacilitySearchResult(
        scope: FacilitySearchScope.nearby,
        status: FacilitySearchStatus.unsupportedCategory,
      );
    }
    return _run(
      scope: FacilitySearchScope.nearby,
      query: nearbyQuery(latitude, longitude, radiusKm, category),
      cacheKey: nearbyCacheKey(latitude, longitude, category, radiusKm),
      label: 'Nearby GPS area',
      category: category,
      cacheTtl: nearbyCacheTtl,
      originLat: latitude,
      originLng: longitude,
    );
  }

  Future<FacilitySearchResult> _run({
    required FacilitySearchScope scope,
    required String query,
    required String cacheKey,
    required String label,
    required String category,
    required Duration cacheTtl,
    double? originLat,
    double? originLng,
  }) async {
    final outcome = await client.run(query);

    if (outcome.ok) {
      cache.reportOnline();
      final places = _parse(outcome.elements!, label, category);
      _sort(places, originLat, originLng);
      if (places.isEmpty) {
        return FacilitySearchResult(
          scope: scope,
          status: FacilitySearchStatus.empty,
          detail: outcome.summary,
        );
      }
      await cache.write(cacheKey, places.map(placeToCache).toList(), cacheTtl);
      return FacilitySearchResult(
        scope: scope,
        status: FacilitySearchStatus.success,
        places: places,
        detail: outcome.summary,
      );
    }

    final failure = outcome.reachedServer
        ? FacilitySearchStatus.apiError
        : FacilitySearchStatus.networkError;
    if (failure == FacilitySearchStatus.networkError) {
      cache.reportOffline();
    } else {
      cache.reportOnline();
    }

    final entry = cache.read(cacheKey);
    if (entry != null && entry.items.isNotEmpty) {
      try {
        final cached = entry.items
            .map((e) => PlaceModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _sort(cached, originLat, originLng);
        return FacilitySearchResult(
          scope: scope,
          status: FacilitySearchStatus.success,
          places: cached,
          dataSource: FacilityDataSource.cache,
          cachedAt: entry.savedAt,
          liveFailure: failure,
          detail: outcome.summary,
        );
      } catch (_) {
        // Corrupt cache entry: fall through and report the live failure.
      }
    }
    return FacilitySearchResult(
      scope: scope,
      status: failure,
      detail: outcome.summary,
    );
  }

  List<PlaceModel> _parse(
      List<Map<String, dynamic>> elements, String city, String category) {
    final seen = <String>{};
    final out = <PlaceModel>[];
    for (final e in elements) {
      final p = placeFromElement(e, city, category);
      if (p != null && seen.add(p.id)) out.add(p);
    }
    return out;
  }

  static void _sort(List<PlaceModel> places, double? lat, double? lng) {
    if (lat != null && lng != null) {
      places.sort((a, b) => GeoMath.distanceKm(lat, lng, a.latitude, a.longitude)
          .compareTo(GeoMath.distanceKm(lat, lng, b.latitude, b.longitude)));
    } else {
      places.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
  }

  static PlaceModel? placeFromElement(
      Map<String, dynamic> element, String city, String category) {
    final tags = Map<String, dynamic>.from(element['tags'] as Map? ?? const {});
    final center = element['center'] as Map?;
    final lat = (element['lat'] as num?)?.toDouble() ??
        (center?['lat'] as num?)?.toDouble() ??
        0;
    final lon = (element['lon'] as num?)?.toDouble() ??
        (center?['lon'] as num?)?.toDouble() ??
        0;
    final name =
        (tags['name'] ?? tags['name:en'] ?? tags['operator'] ?? '').toString().trim();
    if (name.isEmpty || lat == 0 || lon == 0) return null;
    final street = [
      tags['addr:street'],
      tags['addr:housenumber'],
      tags['addr:suburb'],
      tags['addr:neighbourhood']
    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' ');
    final address = [street, tags['addr:city'] ?? city, tags['addr:state'] ?? 'Punjab / Pakistan']
        .where((v) => v.toString().trim().isNotEmpty)
        .join(', ');
    final hours = <String, String>{};
    if (tags['opening_hours'] != null) {
      hours['Listed hours'] = tags['opening_hours'].toString();
    }
    final fee = (tags['fee'] ?? '').toString().toLowerCase();
    final price = fee == 'no'
        ? 'Free'
        : fee == 'yes'
            ? 'Paid (fee listed; amount not specified)'
            : 'Not listed';
    final phone = (tags['phone'] ?? tags['contact:phone'])?.toString();
    return PlaceModel(
      id: 'osm:${element['type']}:${element['id']}',
      name: name,
      description: 'OpenStreetMap mapped place. Operating status is not verified live.',
      latitude: lat,
      longitude: lon,
      address: address,
      city: city,
      rating: 0,
      reviewCount: 0,
      priceRange: price,
      images: const [],
      verified: false,
      verificationStatus: null,
      source: 'OpenStreetMap · map data',
      featured: false,
      phone: phone,
      website: tags['website']?.toString(),
      openingHours: hours,
      categoryName: category,
    );
  }

  static Map<String, dynamic> placeToCache(PlaceModel p) => {
        'id': p.id,
        'name': p.name,
        'description': p.description,
        'location': {
          'coordinates': [p.longitude, p.latitude]
        },
        'address': p.address,
        'city': p.city,
        'rating': p.rating,
        'reviewCount': p.reviewCount,
        'priceRange': p.priceRange,
        'images': p.images,
        'verified': p.verified,
        'verificationStatus': p.verificationStatus,
        'source': p.source,
        'featured': p.featured,
        'phone': p.phone,
        'website': p.website,
        'openingHours': p.openingHours,
        'categoryId': {'name': p.categoryName},
      };
}
