import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/features/places/screens/facility_finder_screen.dart';
import 'package:smartmap_ai/features/places/services/osm_facility_engine.dart';

void main() {
  test('every Essentials category label has an Overpass filter', () {
    final labels = kFacilityTypes.map((t) => t.label).toSet();
    expect(labels, equals(OsmFacilityEngine.filters.keys.toSet()));
  });
}
