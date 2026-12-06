import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/core/data/punjab_81_cities_data.dart';
import 'package:smartmap_ai/core/data/punjab_city_geo.dart';
import 'package:smartmap_ai/features/places/services/facility_search_result.dart';
import 'package:smartmap_ai/features/places/services/osm_facility_engine.dart';
import 'package:smartmap_ai/features/places/services/overpass_client.dart';

import 'support/fakes.dart';

void main() {
  final cities = Punjab81CitiesData.allCities;
  final unresolved = PunjabCityGeo.unresolvedIds.toSet();

  group('81-city geographic dataset', () {
    test('dataset has exactly 81 unique cities', () {
      expect(cities.length, 81);
      expect(cities.map((c) => c.id).toSet().length, 81);
      expect(cities.map((c) => c.name).toSet().length, 81);
    });

    test('every city is either resolved or explicitly listed as unresolved', () {
      for (final c in cities) {
        final geo = PunjabCityGeo.forId(c.id);
        final isUnresolved = unresolved.contains(c.id);
        expect(geo != null || isUnresolved, isTrue, reason: '${c.name} has no geo and is not listed');
        expect(geo != null && isUnresolved, isFalse, reason: '${c.name} is both resolved and unresolved');
      }
      for (final id in unresolved) {
        expect(cities.any((c) => c.id == id), isTrue, reason: 'unknown unresolved id $id');
      }
    });

    test('no city is silently dropped: resolved + unresolved == 81', () {
      final resolvedFromList =
          PunjabCityGeo.all.where((g) => cities.any((c) => c.id == g.id)).length;
      expect(resolvedFromList + unresolved.length, 81);
    });

    for (final c in cities) {
      test('${c.name}: coordinates, window and lookup are valid', () {
        final geo = PunjabCityGeo.forId(c.id);
        if (geo == null) {
          expect(PunjabCityGeo.forName(c.name), isNull);
          return;
        }
        expect(geo.name, c.name);
        expect(PunjabCityGeo.forName(c.name), same(geo));
        expect(PunjabCityGeo.forName(c.name.toUpperCase()), same(geo));
        // Inside the Punjab, Pakistan envelope.
        expect(geo.latitude, inInclusiveRange(27.5, 34.2));
        expect(geo.longitude, inInclusiveRange(69.0, 75.6));
        // Search window is valid, contains the centre and is a sane size.
        expect(geo.bounds.isValid, isTrue);
        expect(geo.bounds.contains(geo.latitude, geo.longitude), isTrue);
        expect(geo.bounds.north - geo.bounds.south, lessThan(0.8));
        expect(geo.bounds.east - geo.bounds.west, lessThan(0.8));
        expect(geo.source, isNotEmpty);
      });
    }

    test('legacy cities from the old picker still resolve', () {
      for (final name in ['Islamabad', 'Murree', 'Attock', 'Lahore', 'Rawalpindi', 'Multan']) {
        expect(PunjabCityGeo.forName(name), isNotNull, reason: name);
      }
    });

    test('distinct cities do not share identical centres', () {
      final seen = <String, String>{};
      for (final g in PunjabCityGeo.all) {
        final key = '${g.latitude},${g.longitude}';
        expect(seen.containsKey(key), isFalse, reason: '${g.name} duplicates ${seen[key]}');
        seen[key] = g.name;
      }
    });
  });

  group('selected-city search works for every city', () {
    for (final c in cities) {
      test('${c.name}: searchCity uses its own window or reports unavailable', () async {
        final transport = FakeTransport({}, fallback: okBody([node(1, 'Test Place', 31.5, 74.3)]));
        final engine = OsmFacilityEngine(
          client: OverpassClient(transport: transport, endpoints: ['https://a.test/api']),
          cache: FakeCache(),
        );
        final result = await engine.searchCity(c.name, 'Hospitals');
        final geo = PunjabCityGeo.forId(c.id);
        expect(result.scope, FacilitySearchScope.city);
        if (geo == null) {
          expect(result.status, FacilitySearchStatus.cityGeoUnavailable);
          expect(transport.calls, isEmpty, reason: 'must not guess a location');
        } else {
          expect(result.status, FacilitySearchStatus.success);
          expect(transport.calls.length, 1);
          expect(transport.calls.single.query, contains(geo.bounds.overpass));
          expect(transport.calls.single.query, isNot(contains('around:')));
        }
      });
    }
  });
}
