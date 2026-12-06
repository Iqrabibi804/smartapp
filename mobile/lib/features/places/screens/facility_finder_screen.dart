import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/data/punjab_81_cities_data.dart';
import '../models/place_model.dart';
import '../services/places_providers.dart';
import '../../../core/widgets/skeleton.dart';
import '../services/osm_facilities_service.dart';
import '../services/facility_search_result.dart';
import '../services/geolocator_gateway.dart';
import '../services/location_outcome.dart';
import 'place_details_screen.dart';
import 'police_directory_screen.dart';

class FacilityType {
  const FacilityType({
    required this.label,
    required this.icon,
    this.query,
    this.categoryName,
  });

  final String label;
  final IconData icon;
  final String? query;
  final String? categoryName;

  String get cacheKey => '$label|${query ?? ''}|${categoryName ?? ''}';
}

const List<FacilityType> kFacilityTypes = [
  FacilityType(
    label: 'Hospitals',
    icon: Icons.local_hospital_rounded,
    categoryName: 'Hospitals & Medical',
  ),
  FacilityType(label: 'Pharmacies', icon: Icons.medication_rounded, query: 'pharmacy'),
  FacilityType(label: 'Petrol pumps', icon: Icons.local_gas_station_rounded, query: 'petrol'),
  FacilityType(label: 'ATMs', icon: Icons.atm_rounded, query: 'ATM'),
  FacilityType(label: 'Police', icon: Icons.local_police_rounded, query: 'police'),
  FacilityType(label: 'Parks', icon: Icons.park_rounded, query: 'park'),
  FacilityType(label: 'Parking', icon: Icons.local_parking_rounded, query: 'parking'),
  FacilityType(
    label: 'Restaurants',
    icon: Icons.restaurant_rounded,
    categoryName: 'Restaurants',
  ),
  FacilityType(label: 'Washrooms', icon: Icons.wc_rounded, query: 'washroom'),
  FacilityType(label: 'Drinking water', icon: Icons.water_drop_rounded, query: 'drinking water'),
];

final facilityResultsProvider =
    FutureProvider.family<List<PlaceModel>, FacilityType>((ref, type) {
  return ref.watch(placesServiceProvider).search(
        query: type.query,
        categoryName: type.categoryName,
      );
});

String facilityVerificationLabel(PlaceModel place) {
  switch (place.verificationStatus) {
    case 'verified':
      return 'Verified';
    case 'community_reported':
      return 'Community reported';
    case 'needs_verification':
      return 'Needs verification';
    default:
      return 'Not verified';
  }
}

class FacilityFinderScreen extends ConsumerStatefulWidget {
  const FacilityFinderScreen({super.key, this.initialType});

  final FacilityType? initialType;

  @override
  ConsumerState<FacilityFinderScreen> createState() => _FacilityFinderScreenState();
}

class _FacilityFinderScreenState extends ConsumerState<FacilityFinderScreen> {
  late FacilityType _selected = widget.initialType ?? kFacilityTypes.first;

  @override
  Widget build(BuildContext context) =>
      _CityFirstEssentialsFlow(initialType: widget.initialType);

}

class _CityFirstEssentialsFlow extends ConsumerStatefulWidget {
  const _CityFirstEssentialsFlow({this.initialType});
  final FacilityType? initialType;

  @override
  ConsumerState<_CityFirstEssentialsFlow> createState() => _CityFirstEssentialsFlowState();
}

class _CityFirstEssentialsFlowState extends ConsumerState<_CityFirstEssentialsFlow> {
  late FacilityType selected = widget.initialType ?? kFacilityTypes.first;
  String? city;
  final citySearch = TextEditingController();
  final osmService = OsmFacilitiesService();
  final LocationGateway locationGateway = const GeolocatorGateway();

  /// City results and GPS results are stored separately and never merged.
  FacilitySearchScope scope = FacilitySearchScope.city;
  FacilitySearchResult? cityResult;
  FacilitySearchResult? nearbyResult;
  LocationOutcome? locationOutcome;
  bool loadingCity = false;
  bool loadingNearby = false;
  double? userLat;
  double? userLng;
  static const nearbyRadiusKm = 80.0;

  /// Incremented whenever the selection changes so late responses are ignored.
  int _requestToken = 0;

  static final cities = Punjab81CitiesData.allCities
      .map((city) => (
            city.name,
            Icons.location_city_rounded,
            const <Color>[
              Color(0xFF1B6A4A),
              Color(0xFFB66B28),
              Color(0xFF4269A8),
              Color(0xFF287F78),
              Color(0xFF9363A9),
              Color(0xFF688B42),
              Color(0xFF4C7E9A),
              Color(0xFF9A6A3A),
              Color(0xFF7C657E),
            ][city.name.length % 9],
          ))
      .toList(growable: false);

  @override
  void dispose() {
    citySearch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncPlaces = ref.watch(facilityResultsProvider(selected));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? AppTokens.surfaceDark : Colors.white;
    final border = dark ? AppTokens.borderDark : AppTokens.border;
    return Scaffold(
      appBar: AppBar(
        leading: city == null ? null : IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => setState(() => city = null),
        ),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(city ?? 'Essentials', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Text(city == null ? 'Choose a city to explore' : selected.label + ' in ' + city!,
              style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
        ]),
      ),
      body: Column(children: [
        SizedBox(height: 52, child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          scrollDirection: Axis.horizontal,
          itemCount: kFacilityTypes.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final type = kFacilityTypes[index];
            final active = type.cacheKey == selected.cacheKey;
            return ChoiceChip(
              selected: active,
              onSelected: (_) => setState(() { selected = type; city = null; _resetResults(); }),
              avatar: Icon(type.icon, size: 16, color: active ? Colors.white : AppTokens.emerald),
              label: Text(type.label),
              labelStyle: TextStyle(fontSize: 12, color: active ? Colors.white : null),
              selectedColor: AppTokens.emerald,
              backgroundColor: surface,
              side: BorderSide(color: active ? AppTokens.emerald : border),
            );
          },
        )),
        Expanded(
          child: city == null
              // City selection must never depend on the legacy directory request.
              // That request may be slow or fail while free OSM data is still usable.
              ? cityPicker(asyncPlaces.valueOrNull ?? const <PlaceModel>[], surface, border)
              : loadingCity
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: Text(
                            'Loading ${selected.label.toLowerCase()} in ${city ?? ''}…',
                            style: const TextStyle(fontSize: 13, color: AppTokens.textSecondary),
                          ),
                        ),
                        Expanded(child: SkeletonList(semanticsLabel: 'Loading ${selected.label.toLowerCase()}')),
                      ],
                    )
                  : cityResults(surface, border),
        ),
      ]),
    );
  }

  void _resetResults() {
    _requestToken++;
    scope = FacilitySearchScope.city;
    cityResult = null;
    nearbyResult = null;
    locationOutcome = null;
    userLat = null;
    userLng = null;
    loadingCity = false;
    loadingNearby = false;
  }

  /// Loads facilities inside the selected city's own search area.
  /// GPS is not touched here: the user's physical location is irrelevant to
  /// which city they chose to explore.
  Future<void> selectCity(String selectedCity) async {
    setState(() {
      _resetResults();
      city = selectedCity;
      loadingCity = true;
    });
    final token = _requestToken;
    final result = await osmService.searchCity(selectedCity, selected.label);
    if (!mounted || token != _requestToken) return;
    setState(() {
      cityResult = result;
      loadingCity = false;
    });
  }

  Future<void> retryCity() {
    final name = city;
    return name == null ? Future.value() : selectCity(name);
  }

  void showCityScope() => setState(() => scope = FacilitySearchScope.city);

  /// Switches to GPS results. Already-loaded results are reused; failed or
  /// missing ones are (re)requested.
  Future<void> showNearbyScope() async {
    setState(() => scope = FacilitySearchScope.nearby);
    final loaded = nearbyResult != null && !nearbyResult!.isFailure;
    if (!loaded && !loadingNearby) await loadNearby();
  }

  Future<void> loadNearby() async {
    final token = _requestToken;
    final type = selected;
    setState(() {
      loadingNearby = true;
      nearbyResult = null;
      locationOutcome = null;
    });
    final location = await resolveUserLocation(locationGateway);
    if (!mounted || token != _requestToken) return;
    if (!location.isGranted) {
      setState(() {
        locationOutcome = location;
        loadingNearby = false;
      });
      return;
    }
    final lat = location.latitude!, lng = location.longitude!;
    setState(() {
      userLat = lat;
      userLng = lng;
      locationOutcome = location;
    });
    final result = await osmService.searchNearby(lat, lng, type.label, radiusKm: nearbyRadiusKm);
    if (!mounted || token != _requestToken) return;
    setState(() {
      nearbyResult = result;
      loadingNearby = false;
    });
  }

  Widget cityPicker(List<PlaceModel> all, Color surface, Color border) {
    final shown = cities.where((c) => c.$1.toLowerCase().contains(citySearch.text.trim().toLowerCase())).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 120), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF0B5D3B), Color(0xFF16815A)]),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(children: [
          Container(width: 50, height: 50, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .15), borderRadius: BorderRadius.circular(15)),
              child: Icon(selected.icon, color: Colors.white, size: 26)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Select a City', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Browse ' + selected.label.toLowerCase() + ' by city', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ])),
        ]),
      ),
      const SizedBox(height: 15),
      TextField(controller: citySearch, onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: 'Search city', prefixIcon: const Icon(Icons.search_rounded),
          filled: true, fillColor: surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)))),
      const SizedBox(height: 14),
      GridView.builder(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        itemCount: shown.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 650 ? 3 : 2,
          crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 136),
        itemBuilder: (context, i) {
          final c = shown[i];
          return Material(color: surface, borderRadius: BorderRadius.circular(18),
            child: InkWell(borderRadius: BorderRadius.circular(18), onTap: () => selectCity(c.$1),
              child: Container(padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: border)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: c.$3.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)),
                    child: Icon(c.$2, color: c.$3, size: 23)),
                  const Spacer(),
                  Text(c.$1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  const Text('Tap to load map data',
                    style: TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
                ]))));
        },
      ),
      const SizedBox(height: 12),
      const Text('Place data © OpenStreetMap contributors. Coverage varies from city to city.', style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
    ]);
  }

  Widget scopeToggle() {
    final nearby = scope == FacilitySearchScope.nearby;
    return Wrap(spacing: 8, runSpacing: 6, children: [
      ChoiceChip(
        key: const ValueKey('scope-city'),
        selected: !nearby,
        onSelected: (_) => showCityScope(),
        avatar: Icon(Icons.location_city_rounded, size: 16, color: !nearby ? Colors.white : AppTokens.emerald),
        label: Text('In ' + city!),
        labelStyle: TextStyle(fontSize: 12, color: !nearby ? Colors.white : null),
        selectedColor: AppTokens.emerald,
      ),
      ChoiceChip(
        key: const ValueKey('scope-nearby'),
        selected: nearby,
        onSelected: (_) => showNearbyScope(),
        avatar: Icon(Icons.my_location_rounded, size: 16, color: nearby ? Colors.white : AppTokens.emerald),
        label: const Text('Near me (80 km)'),
        labelStyle: TextStyle(fontSize: 12, color: nearby ? Colors.white : null),
        selectedColor: AppTokens.emerald,
      ),
    ]);
  }

  Widget cityResults(Color surface, Color border) {
    final nearby = scope == FacilitySearchScope.nearby;
    final noun = selected.label.toLowerCase();
    final children = <Widget>[scopeToggle(), const SizedBox(height: 14)];

    if (!nearby) {
      final r = cityResult;
      if (r != null) {
        children.addAll(resultsSection(
          r,
          surface,
          border,
          headline: r.places.length.toString() + ' ' + countLabel() + ' in ' + city!,
          subtitle: 'Inside the ' + city! + ' search area · not based on your GPS location',
          emptyTitle: 'No mapped ' + noun + ' found in ' + city!,
          emptyMessage: 'OpenStreetMap returned no named places inside the ' + city! +
              ' search area. This does not mean the city has none - try "Near me" or check again later.',
          onRetry: retryCity,
        ));
      }
    } else if (loadingNearby) {
      children.addAll([
        const SizedBox(height: 40),
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 12),
        Center(child: Text(
          userLat == null ? 'Getting your location…' : 'Searching near you…',
          style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
        )),
      ]);
    } else if (locationOutcome != null && !locationOutcome!.isGranted) {
      children.add(_EmptyState(
        icon: Icons.location_off_rounded,
        title: switch (locationOutcome!.failure!) {
          LocationFailure.servicesDisabled => 'Location is turned off',
          LocationFailure.permissionDenied => 'Location permission needed',
          LocationFailure.permissionDeniedForever => 'Location permission is blocked',
          LocationFailure.timeout => 'Could not get your location',
          LocationFailure.unavailable => 'Location unavailable',
        },
        message: locationOutcome!.message,
        action: TextButton.icon(
          key: const ValueKey('retry-location'),
          onPressed: loadNearby,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Try again'),
        ),
      ));
    } else if (nearbyResult != null) {
      children.addAll(resultsSection(
        nearbyResult!,
        surface,
        border,
        headline: nearbyResult!.places.length.toString() + ' ' + countLabel() + ' within 80 km of your GPS location',
        subtitle: 'Sorted closest first · based on where this device is, not on the selected city ($city)',
        emptyTitle: 'No mapped ' + noun + ' within 80 km of you',
        emptyMessage: 'OpenStreetMap returned no named places in this radius. '
            'This does not mean none exist - coverage varies.',
        onRetry: loadNearby,
      ));
    }
    children.addAll([const SizedBox(height: 20), faqPanel()]);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 120), children: children);
  }

  /// One results block: headline, data-source banner, cards or a status panel.
  /// Failure, empty and cached states are visually and textually distinct.
  List<Widget> resultsSection(
    FacilitySearchResult r,
    Color surface,
    Color border, {
    required String headline,
    required String subtitle,
    required String emptyTitle,
    required String emptyMessage,
    required Future<void> Function() onRetry,
  }) {
    final retry = TextButton.icon(
      key: const ValueKey('retry-search'),
      onPressed: onRetry,
      icon: const Icon(Icons.refresh_rounded, size: 18),
      label: const Text('Try again'),
    );
    if (!r.hasPlaces) {
      final panel = switch (r.status) {
        FacilitySearchStatus.networkError => _EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Cannot reach the map data servers',
            message: 'Check your internet connection and try again. No saved results exist for this search yet.',
            action: retry),
        FacilitySearchStatus.apiError => _EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Map data service had a problem',
            message: 'You appear to be online, but the OpenStreetMap servers returned an error or are busy. Try again in a moment.',
            action: retry),
        FacilitySearchStatus.cityGeoUnavailable => _EmptyState(
            icon: Icons.map_outlined,
            title: 'Search area for ' + city! + ' is not set up yet',
            message: 'Verified map coordinates for this city have not been added, so SmartMap will not guess. '
                'Use "Near me (80 km)" to search around your GPS location instead.'),
        FacilitySearchStatus.unsupportedCategory => const _EmptyState(
            icon: Icons.info_outline_rounded,
            title: 'This category is not available',
            message: 'Choose another facility type.'),
        _ => _EmptyState(title: emptyTitle, message: emptyMessage),
      };
      return [panel];
    }
    return [
      Text(headline, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
      const SizedBox(height: 8),
      if (r.isFromCache) cachedBanner(r),
      const Text('OpenStreetMap data · not live operating status', style: TextStyle(fontSize: 10.5, color: AppTokens.textSecondary)),
      const SizedBox(height: 10),
      ...r.places.map((p) => facilityCard(p, surface, border)),
      const Padding(padding: EdgeInsets.only(top: 4), child: Text('Map data © OpenStreetMap contributors', style: TextStyle(fontSize: 10, color: AppTokens.textSecondary))),
    ];
  }

  Widget cachedBanner(FacilitySearchResult r) {
    final why = r.liveFailure == FacilitySearchStatus.apiError
        ? 'the map data service is having problems'
        : 'you appear to be offline';
    final saved = r.cachedAt == null ? '' : ' (saved ' + savedLabel(r.cachedAt!) + ')';
    return Container(
      key: const ValueKey('cached-banner'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        const Icon(Icons.history_rounded, size: 18, color: Color(0xFF8A6D00)),
        const SizedBox(width: 8),
        Expanded(child: Text(
          'Showing saved results' + saved + ' because ' + why + '. They may be out of date.',
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF5C4A00)),
        )),
      ]),
    );
  }

  String savedLabel(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return d.inMinutes.toString() + ' min ago';
    if (d.inDays < 1) return d.inHours.toString() + ' h ago';
    return d.inDays.toString() + ' d ago';
  }

  Widget facilityCard(PlaceModel p, Color surface, Color border) {
    final verified = p.verificationStatus == 'verified' || p.verified;
    final hours = p.openingHours.isEmpty ? 'Hours not listed' : p.openingHours.values.join(' · ');
    final price = p.priceRange.toLowerCase().contains('free') ? 'Free'
        : (p.priceRange.toLowerCase() == 'unknown' || p.priceRange.toLowerCase() == 'medium')
            ? 'Price not listed' : 'Paid · ' + p.priceRange;
    final mapUrl = 'https://www.openstreetmap.org/?mlat=' + p.latitude.toString() +
        '&mlon=' + p.longitude.toString() + '#map=17/' + p.latitude.toString() + '/' + p.longitude.toString();
    return Container(margin: const EdgeInsets.only(bottom: 11), padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 43, height: 43, decoration: BoxDecoration(color: AppTokens.emerald.withValues(alpha: .10), borderRadius: BorderRadius.circular(13)),
            child: Icon(selected.icon, color: AppTokens.emerald)),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            if (verified) const Padding(padding: EdgeInsets.only(top: 5), child: _VerifiedBadge()),
          ])),
          if (!p.id.startsWith('osm:'))
            IconButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaceDetailsScreen(placeId: p.id))),
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        const SizedBox(height: 11),
        _FacilityInfo(icon: Icons.place_outlined, text: p.address.isEmpty ? 'Address not listed' : p.address),
        if (scope == FacilitySearchScope.nearby && userLat != null && userLng != null) ...[
          const SizedBox(height: 6),
          _FacilityInfo(icon: Icons.near_me_outlined, text: distanceText(OsmFacilitiesService.distanceKm(userLat!, userLng!, p.latitude, p.longitude))),
        ],
        const SizedBox(height: 6),
        _FacilityInfo(icon: Icons.schedule_rounded, text: hours),
        const SizedBox(height: 6),
        _FacilityInfo(icon: Icons.payments_outlined, text: price),
        if (p.phone?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 6), _FacilityInfo(icon: Icons.phone_outlined, text: p.phone!),
        ],
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: p.latitude == 0 && p.longitude == 0 ? null : () => launchUrl(Uri.parse(mapUrl), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.directions_rounded, size: 18), label: const Text('Directions / Map'),
          style: FilledButton.styleFrom(backgroundColor: AppTokens.emerald, padding: const EdgeInsets.symmetric(vertical: 12)),
        )),
      ]));
  }

  Widget faqPanel() {
    final items = faqItems(city!, selected.label);
    return Material(
      color: AppTokens.emerald.withValues(alpha: .045),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTokens.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('FAQs about ' + selected.label + ' in ' + city!,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Helpful city-specific guidance', style: TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
          const SizedBox(height: 8),
          ...items.map((f) => ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 10),
            title: Text(f.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(f.$2, style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppTokens.textSecondary)),
              ),
            ],
          )),
        ]),
      ),
    );
  }

  String countLabel() => switch (selected.label) {
    'Parks' => 'Parks', 'Parking' => 'Parking Areas', 'ATMs' => 'ATMs',
    'Hospitals' => 'Hospitals', 'Restaurants' => 'Restaurants',
    'Pharmacies' => 'Pharmacies', 'Petrol pumps' => 'Petrol Pumps',
    'Police' => 'Police Facilities', 'Washrooms' => 'Washrooms', _ => 'Places',
  };
}

bool matchesCity(PlaceModel p, String city) {
  final aliases = <String, List<String>>{
    'Islamabad': ['islamabad', 'ict'], 'Rawalpindi': ['rawalpindi', 'pindi'],
    'Lahore': ['lahore'], 'Attock': ['attock'], 'Multan': ['multan'],
    'Sahiwal': ['sahiwal'], 'Murree': ['murree'],
    'Faisalabad': ['faisalabad', 'lyallpur'], 'Gujranwala': ['gujranwala'],
  };
  final terms = aliases[city] ?? [city.toLowerCase()];
  final cityField = (p.city ?? '').toLowerCase();
  final address = p.address.toLowerCase();
  return terms.any((term) => cityField == term || cityField.contains(term) || address.contains(term));
}

List<(String, String)> faqItems(String city, String category) {
  final route = 'For ' + city + ', use the listed address and open map directions before travelling. If the pin looks wrong, choose another result.';
  switch (category) {
    case 'Hospitals': return [
      ('How do I find emergency care in ' + city + '?', 'Use the list to locate hospitals and call ahead where possible. This directory does not confirm emergency capacity or bed availability.'),
      ('Are services and hours guaranteed?', 'No. Contact the hospital to confirm its current emergency department, services and operating status.'),
      ('How do I get there?', route),
    ];
    case 'Parks': return [
      ('Which parks can I visit in ' + city + '?', 'The entries above are the parks currently listed for ' + city + '. Check local signage and management notices before entering.'),
      ('Are parks free?', 'Entry fees may vary by park, attraction or event. Confirm the current fee at the entrance.'),
      ('What are the park timings?', 'Timings appear only when available in the directory. Confirm locally, especially on holidays.'),
    ];
    case 'Parking': return [
      ('Where can I park in ' + city + '?', 'Use the listed parking areas and map directions. Follow traffic signs and keep emergency access clear.'),
      ('Is parking free or paid?', 'The label uses available directory information. Confirm the current fee at the entrance.'),
      ('Can I reserve a space?', 'This directory does not provide live parking-space availability or reservations.'),
    ];
    case 'ATMs': return [
      ('Are these ATMs working now?', 'The directory does not provide live cash or machine status. Check the ATM before relying on it.'),
      ('Is an ATM open 24/7?', 'Access hours are not guaranteed by this listing. Confirm with the bank or ATM operator.'),
      ('How do I reach one?', route),
    ];
    case 'Restaurants': return [
      ('How can I find restaurants in ' + city + '?', 'Browse the city-filtered entries and open map directions to check the exact location.'),
      ('Are menu prices current?', 'Menu and prices can change. Confirm directly with the restaurant.'),
      ('How can I check opening status?', 'Call the restaurant or check its current notice; a directory listing alone does not confirm it is open.'),
    ];
    default: return [
      ('How do I use ' + category + ' in ' + city + '?', route),
      ('Is this live availability?', 'These are city-filtered directory results. They do not guarantee current operation or availability.'),
      ('How can I confirm details?', 'Call the facility where a number is shown or check with its official operator.'),
    ];
  }
}

class _FacilityInfo extends StatelessWidget {
  const _FacilityInfo({required this.icon, required this.text});
  final IconData icon; final String text;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 15, color: AppTokens.textSecondary), const SizedBox(width: 7),
    Expanded(child: Text(text, style: const TextStyle(fontSize: 12, height: 1.35, color: AppTokens.textSecondary))),
  ]);
}

class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: AppTokens.emerald.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
    child: const Text('Verified', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTokens.emerald)),
  );
}

String distanceText(double km) => km < 1 ? '${(km * 1000).round()} m away' : '${km.toStringAsFixed(1)} km away';

String _dateOnly(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  final d = parsed.day.toString().padLeft(2, '0');
  final m = parsed.month.toString().padLeft(2, '0');
  return '$d/$m/${parsed.year}';
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.title,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.action,
  });

  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: AppTokens.textSecondary),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppTokens.textSecondary,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 10), action!],
          ],
        ),
      ),
    );
  }
}
