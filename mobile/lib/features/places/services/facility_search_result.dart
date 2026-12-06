import '../models/place_model.dart';

/// Which kind of search produced a result. City and GPS results are never
/// merged or substituted for each other.
enum FacilitySearchScope { city, nearby }

enum FacilitySearchStatus {
  /// At least one place was returned (live or from the saved cache).
  success,

  /// A server answered normally but no named places matched. This is not proof
  /// that none exist; OpenStreetMap coverage varies.
  empty,

  /// The selected city has no verified coordinates/search window yet.
  cityGeoUnavailable,

  /// No Overpass server could be reached (DNS, offline, timeout, CORS).
  networkError,

  /// A server was reached but failed: HTTP error, rate limit, bad response.
  apiError,

  unsupportedCategory,
}

enum FacilityDataSource { live, cache }

class FacilitySearchResult {
  const FacilitySearchResult({
    required this.scope,
    required this.status,
    this.places = const [],
    this.dataSource = FacilityDataSource.live,
    this.cachedAt,
    this.liveFailure,
    this.detail,
  });

  final FacilitySearchScope scope;
  final FacilitySearchStatus status;
  final List<PlaceModel> places;
  final FacilityDataSource dataSource;

  /// When cached data was saved (only for [FacilityDataSource.cache]).
  final DateTime? cachedAt;

  /// Why live data was unavailable when cached data is shown instead.
  final FacilitySearchStatus? liveFailure;

  /// Technical detail for logs/diagnostics. Not shown to users verbatim.
  final String? detail;

  bool get hasPlaces => places.isNotEmpty;
  bool get isFromCache => dataSource == FacilityDataSource.cache;
  bool get isFailure =>
      status == FacilitySearchStatus.networkError ||
      status == FacilitySearchStatus.apiError ||
      status == FacilitySearchStatus.cityGeoUnavailable ||
      status == FacilitySearchStatus.unsupportedCategory;
}
