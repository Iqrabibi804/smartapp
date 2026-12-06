import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/core/data/punjab_81_cities_data.dart';
import 'package:smartmap_ai/core/data/punjab_city_geo.dart';
import 'package:smartmap_ai/features/places/services/facility_cache.dart';
import 'package:smartmap_ai/features/places/services/facility_search_result.dart';
import 'package:smartmap_ai/features/places/services/osm_facility_engine.dart';
import 'package:smartmap_ai/features/places/services/overpass_client.dart';

import 'support/fakes.dart';

const hostA = 'a.test';
const hostB = 'b.test';
const hostC = 'c.test';
const endpoints = ['https://a.test/api', 'https://b.test/api', 'https://c.test/api'];

const conn = OverpassTransportException(OverpassFailureKind.connection, 'dns');
const timeout = OverpassTransportException(OverpassFailureKind.timeout, 'slow');

OsmFacilityEngine build(FakeTransport t, FakeCache c, {List<Duration>? delays}) {
  return OsmFacilityEngine(
    client: OverpassClient(
      transport: t,
      endpoints: endpoints,
      delay: (d) async => delays?.add(d),
    ),
    cache: c,
  );
}

void main() {
  group('city search', () {
    test('queries only the selected city window, never GPS, sorted by name', () async {
      final t = FakeTransport({}, fallback: okBody([
        node(1, 'Zeta Hospital', 33.77, 72.36),
        node(2, 'Alpha Hospital', 33.76, 72.35),
      ]));
      final r = await build(t, FakeCache()).searchCity('Attock', 'Hospitals');
      expect(r.status, FacilitySearchStatus.success);
      expect(r.scope, FacilitySearchScope.city);
      expect(r.isFromCache, isFalse);
      expect(r.places.map((p) => p.name).toList(), ['Alpha Hospital', 'Zeta Hospital']);
      final q = t.calls.single.query;
      expect(q, contains(PunjabCityGeo.forName('Attock')!.bounds.overpass));
      expect(q, isNot(contains('around:')));
    });

    test('city without verified coordinates reports cityGeoUnavailable, no request', () async {
      final unresolvedIds = PunjabCityGeo.unresolvedIds;
      if (unresolvedIds.isEmpty) return; // every city resolved; nothing to check
      final name = Punjab81CitiesData.getById(unresolvedIds.first).name;
      final t = FakeTransport({});
      final r = await build(t, FakeCache()).searchCity(name, 'Hospitals');
      expect(r.status, FacilitySearchStatus.cityGeoUnavailable);
      expect(r.isFailure, isTrue);
      expect(t.calls, isEmpty);
    });

    test('unknown category is rejected without a request', () async {
      final t = FakeTransport({});
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Spaceports');
      expect(r.status, FacilitySearchStatus.unsupportedCategory);
      expect(t.calls, isEmpty);
    });
  });

  group('GPS nearby search', () {
    test('uses the radius around the GPS point and sorts closest first', () async {
      final t = FakeTransport({}, fallback: okBody([
        node(1, 'Far', 33.90, 72.60),
        node(2, 'Near', 33.801, 72.501),
      ]));
      final r = await build(t, FakeCache()).searchNearby(33.80, 72.50, 'Pharmacies');
      expect(r.scope, FacilitySearchScope.nearby);
      expect(r.places.map((p) => p.name).toList(), ['Near', 'Far']);
      expect(t.calls.single.query, contains('around:80000,33.8,72.5'));
      expect(t.calls.single.query, isNot(contains('33.70,72.10')));
    });

    test('Hameed/Attock mismatch: GPS result is never replaced by city result', () async {
      // User is physically ~15 km from Attock but not in it; Attock is selected.
      const userLat = 33.65, userLng = 72.45;
      final attock = PunjabCityGeo.forName('Attock')!;
      final t = FakeTransport({}, fallback: okBody(const []));
      final engine = build(t, FakeCache());

      final nearby = await engine.searchNearby(userLat, userLng, 'Hospitals');
      expect(nearby.status, FacilitySearchStatus.empty);
      expect(nearby.scope, FacilitySearchScope.nearby);
      expect(nearby.places, isEmpty);
      // The only request was the GPS one; no silent city fallback happened.
      expect(t.calls.length, 1);
      expect(t.calls.single.query, contains('around:'));
      expect(t.calls.single.query, isNot(contains(attock.bounds.overpass)));

      // The selected-city search is a separate, explicit call with its own window.
      await engine.searchCity('Attock', 'Hospitals');
      expect(t.calls.length, 2);
      expect(t.calls.last.query, contains(attock.bounds.overpass));
      expect(t.calls.last.query, isNot(contains('around:')));
    });

    test('city and nearby results use different cache entries', () async {
      final cache = FakeCache();
      final t = FakeTransport({}, fallback: okBody([node(1, 'X', 33.77, 72.36)]));
      final engine = build(t, cache);
      await engine.searchCity('Attock', 'Hospitals');
      await engine.searchNearby(33.77, 72.36, 'Hospitals');
      expect(cache.store.keys.length, 2);
      expect(cache.store.keys.where((k) => k.startsWith('osm:nearby:')).length, 1);
      expect(cache.store.keys.where((k) => k.startsWith('osm:facilities:')).length, 1);
    });

    test('nearby cache is re-sorted for the current position', () async {
      final cache = FakeCache();
      final okT = FakeTransport({}, fallback: okBody([
        node(1, 'East', 33.80, 72.60),
        node(2, 'West', 33.80, 72.40),
      ]));
      await build(okT, cache).searchNearby(33.80, 72.401, 'Parks');
      // Offline, from a slightly different (same ~1 km cell) position.
      final offT = FakeTransport({}, fallback: conn);
      final r = await build(offT, cache).searchNearby(33.80, 72.404, 'Parks');
      expect(r.isFromCache, isTrue);
      expect(r.places.first.name, 'West');
    });
  });

  group('failure scenarios are distinct', () {
    test('no facilities (valid empty response) is not an error', () async {
      final t = FakeTransport({}, fallback: okBody(const []));
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Washrooms');
      expect(r.status, FacilitySearchStatus.empty);
      expect(r.isFailure, isFalse);
      expect(t.calls.length, 1, reason: 'a valid empty answer needs no more mirrors');
    });

    test('elements without names are treated as empty, duplicates removed', () async {
      final t = FakeTransport({}, fallback: okBody([
        node(1, null, 31.5, 74.3),
        node(2, 'Dup', 31.5, 74.3),
        node(2, 'Dup', 31.5, 74.3),
      ]));
      final r = await build(t, FakeCache()).searchCity('Lahore', 'ATMs');
      expect(r.places.length, 1);
    });

    test('all mirrors unreachable and no cache -> networkError, marked offline', () async {
      final cache = FakeCache();
      final t = FakeTransport({}, fallback: conn);
      final r = await build(t, cache).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.networkError);
      expect(r.places, isEmpty);
      expect(cache.events, contains('offline'));
      expect(t.calls.length, 3, reason: 'one try per mirror, no wasted retries');
    });

    test('timeouts count as network failures and skip to the next mirror', () async {
      final t = FakeTransport({
        hostA: [timeout],
        hostB: [timeout],
        hostC: [okBody([node(1, 'Found', 31.5, 74.3)])],
      });
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.success);
      expect(t.calls.map((c) => Uri.parse(c.endpoint).host).toList(), [hostA, hostB, hostC]);
    });

    test('servers answering 503 -> apiError (not networkError), after bounded retries', () async {
      final cache = FakeCache();
      final delays = <Duration>[];
      final t = FakeTransport({}, fallback: const OverpassHttpResponse(503, 'busy'));
      final r = await build(t, cache, delays: delays).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.apiError);
      expect(t.calls.length, 6, reason: '3 mirrors x 2 attempts');
      expect(delays.length, 3, reason: 'one backoff per mirror');
      expect(cache.events, isNot(contains('offline')), reason: 'internet works; API is failing');
    });

    test('429 then success on retry', () async {
      final t = FakeTransport({
        hostA: [
          const OverpassHttpResponse(429, 'slow down'),
          okBody([node(1, 'Recovered', 31.5, 74.3)]),
        ],
      });
      final delays = <Duration>[];
      final r = await build(t, FakeCache(), delays: delays).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.success);
      expect(t.calls.length, 2);
      expect(delays.length, 1);
    });

    test('400 (bad query) stops immediately', () async {
      final t = FakeTransport({}, fallback: const OverpassHttpResponse(400, 'syntax'));
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.apiError);
      expect(t.calls.length, 1);
    });

    test('HTML/garbage body is an apiError, not an empty result', () async {
      final t = FakeTransport({}, fallback: const OverpassHttpResponse(200, '<html>oops</html>'));
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.apiError);
    });

    test('empty list with a runtime-error remark is an apiError, not "no results"', () async {
      final t = FakeTransport({},
          fallback: okBody(const [], remark: 'runtime error: Query timed out'));
      final r = await build(t, FakeCache()).searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.apiError);
    });

    test('a mirror that fails is skipped and the working one is promoted', () async {
      final t = FakeTransport({
        hostA: [conn],
        hostB: [okBody([node(1, 'Ok', 31.5, 74.3)])],
      });
      final client = OverpassClient(
          transport: t, endpoints: endpoints, delay: (_) async {});
      final engine = OsmFacilityEngine(client: client, cache: FakeCache());
      await engine.searchCity('Lahore', 'Hospitals');
      expect(Uri.parse(client.endpointOrder.first).host, hostB);
    });
  });

  group('offline cache', () {
    test('network failure with cached data shows cache, labelled with reason and time', () async {
      final cache = FakeCache();
      await build(FakeTransport({}, fallback: okBody([node(1, 'Saved Clinic', 31.5, 74.3)])), cache)
          .searchCity('Lahore', 'Hospitals');
      final r = await build(FakeTransport({}, fallback: conn), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.success);
      expect(r.isFromCache, isTrue);
      expect(r.liveFailure, FacilitySearchStatus.networkError);
      expect(r.cachedAt, isNotNull);
      expect(r.places.single.name, 'Saved Clinic');
    });

    test('API failure with cached data also reports the API reason', () async {
      final cache = FakeCache();
      await build(FakeTransport({}, fallback: okBody([node(1, 'Saved', 31.5, 74.3)])), cache)
          .searchCity('Lahore', 'Hospitals');
      final r = await build(
              FakeTransport({}, fallback: const OverpassHttpResponse(502, '')), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r.isFromCache, isTrue);
      expect(r.liveFailure, FacilitySearchStatus.apiError);
    });

    test('a live empty answer is not replaced by stale cache', () async {
      final cache = FakeCache();
      await build(FakeTransport({}, fallback: okBody([node(1, 'Old', 31.5, 74.3)])), cache)
          .searchCity('Lahore', 'Hospitals');
      final r = await build(FakeTransport({}, fallback: okBody(const [])), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.empty);
      expect(r.isFromCache, isFalse);
    });

    test('corrupt cache entry falls through to the live failure', () async {
      final cache = FakeCache();
      cache.store[OsmFacilityEngine.cityCacheKey('Lahore', 'Hospitals')] =
          FacilityCacheEntry([
        <String, dynamic>{'id': 7, 'name': <String>['not', 'a', 'string'], 'location': 'bad'}
      ]);
      final r = await build(FakeTransport({}, fallback: conn), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r.status, FacilitySearchStatus.networkError);
    });

    test('network restored after offline returns live data again', () async {
      final cache = FakeCache();
      final r1 = await build(FakeTransport({}, fallback: conn), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r1.status, FacilitySearchStatus.networkError);
      final r2 = await build(
              FakeTransport({}, fallback: okBody([node(1, 'Back', 31.5, 74.3)])), cache)
          .searchCity('Lahore', 'Hospitals');
      expect(r2.status, FacilitySearchStatus.success);
      expect(r2.isFromCache, isFalse);
      expect(cache.events.last, startsWith('write:'));
    });
  });

  group('category queries', () {
    const expectedTag = {
      'Hospitals': 'hospital|clinic|doctors',
      'Pharmacies': '"amenity"="pharmacy"',
      'Petrol pumps': '"amenity"="fuel"',
      'ATMs': '"amenity"="atm"',
      'Police': '"amenity"="police"',
      'Parks': '"leisure"="park"',
      'Parking': '"amenity"="parking"',
      'Restaurants': 'restaurant|fast_food|cafe',
      'Washrooms': '"amenity"="toilets"',
      'Drinking water': '"amenity"="drinking_water"',
    };
    for (final e in expectedTag.entries) {
      test('${e.key}: city and nearby queries carry the right OSM tag', () async {
        final t = FakeTransport({}, fallback: okBody(const []));
        final engine = build(t, FakeCache());
        await engine.searchCity('Lahore', e.key);
        await engine.searchNearby(31.5, 74.3, e.key);
        for (final c in t.calls) {
          expect(c.query, contains(e.value));
          expect(c.query, contains('out center tags'));
        }
      });
    }
  });
}
