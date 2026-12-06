# City geographic data

`lib/core/data/punjab_city_geo_data.dart` is generated. Do not edit it by hand.

Centres come from GeoNames. The search windows are derived from each centre
(population tier) or are the hand-curated boxes that shipped earlier. They are
Overpass search windows, not administrative boundaries.

## Regenerate
```
pip install geonamescache
npm i all-the-cities            # optional, adds smaller towns
ATC_PATH=$(pwd)/node_modules/all-the-cities python3 tool/city_geo/generate_city_geo.py
```

## Add a city the sources do not contain
1. Look the city up yourself, e.g.
   `curl -A "SmartMapPunjab-dev" "https://nominatim.openstreetmap.org/search?q=Taxila,+Punjab,+Pakistan&format=json&limit=3"`
2. Check the result is the right place (district, population, map).
3. Add an entry to `city_geo_overrides.json`:
```
[{"id": "taxila", "lat": 33.7463, "lon": 72.8397, "source": "Nominatim", "note": "verified by <name>, <date>"}]
```
4. Re-run the generator, then `flutter test`.
The values above are an example of the format only and are NOT verified.
