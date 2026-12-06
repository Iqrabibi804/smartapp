import '../../../core/data/punjab_city_geo.dart';
import '../../../core/offline/offline_cache.dart';
import '../models/place_model.dart';
import 'dio_overpass_transport.dart';
import 'facility_cache.dart';
import 'facility_search_result.dart';
import 'osm_facility_engine.dart';
import 'overpass_client.dart';

/// Free OpenStreetMap POI lookup. OSM is map data, not live operating status.
///
/// City search and GPS search are separate methods and never substitute for
/// each other. Search logic lives in [OsmFacilityEngine].
class OsmFacilitiesService {
  OsmFacilitiesService({OsmFacilityEngine? engine})
      : _engine = engine ??
            OsmFacilityEngine(
              client: OverpassClient(
                transport: DioOverpassTransport(),
                endpoints: OsmFacilityEngine.defaultEndpoints,
              ),
              cache: OfflineCacheStore(),
            );

  final OsmFacilityEngine _engine;

  Future<FacilitySearchResult> searchCity(String city, String category) =>
      _engine.searchCity(city, category);

  Future<FacilitySearchResult> searchNearby(
    double latitude,
    double longitude,
    String category, {
    double radiusKm = 80,
  }) =>
      _engine.searchNearby(latitude, longitude, category, radiusKm: radiusKm);

  /// Legacy list-returning API. Throws [StateError] on failure so callers that
  /// still use it cannot mistake a failure for "no results".
  Future<List<PlaceModel>> fetchCity(String city, String category) async =>
      _unwrap(await searchCity(city, category));

  Future<List<PlaceModel>> fetchNearby(
    double latitude,
    double longitude,
    String category, {
    double radiusKm = 80,
  }) async =>
      _unwrap(await searchNearby(latitude, longitude, category, radiusKm: radiusKm));

  List<PlaceModel> _unwrap(FacilitySearchResult r) {
    if (r.isFailure) {
      throw StateError('Facility search failed: ${r.status.name}');
    }
    return r.places;
  }

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) =>
      GeoMath.distanceKm(lat1, lon1, lat2, lon2);
}

/// Adapts [OfflineCache] to the engine's cache interface.
class OfflineCacheStore implements FacilityCacheStore {
  @override
  FacilityCacheEntry? read(String key) {
    final raw = OfflineCache.instance.read(key);
    if (raw is! List) return null;
    try {
      return FacilityCacheEntry(
        raw.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        savedAt: OfflineCache.instance.savedAtOf(key),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, List<Map<String, dynamic>> items, Duration ttl) =>
      OfflineCache.instance.put(key, items, ttl: ttl);

  @override
  void reportOnline() => OfflineCache.instance.reportOnline();

  @override
  void reportOffline() => OfflineCache.instance.reportOffline();
}
