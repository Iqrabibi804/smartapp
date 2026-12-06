#!/usr/bin/env python3
"""Generate lib/core/data/punjab_city_geo_data.dart for the 81 Punjab cities.

Sources (no coordinates are invented):
  * GeoNames via the `geonamescache` PyPI package (pip install geonamescache)
  * GeoNames via the `all-the-cities` npm package (optional; set ATC_PATH to
    the node_modules/all-the-cities directory)
  * city_geo_overrides.json: coordinates you verified yourself (e.g. with
    Nominatim) for cities the sources above do not contain.

Search boxes are DERIVED from the verified centre point (population tier) or
taken from the legacy hand-curated boxes that already shipped for 7 cities.
They are search windows for Overpass, not administrative boundaries.

Usage (from mobile/):  python3 tool/city_geo/generate_city_geo.py
"""
import json, math, os, re, subprocess, sys, unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'lib/core/data/punjab_81_cities_data.dart'
OUT = ROOT / 'lib/core/data/punjab_city_geo_data.dart'
OVERRIDES = Path(__file__).with_name('city_geo_overrides.json')

# Dataset spelling -> GeoNames primary name (reviewed variants).
VARIANT = {'Haroonabad': 'Harunabad', 'Jatoi': 'Jatoi Shimali',
           'Phool Nagar (Bhai Pheru)': 'Phool Nagar',
           'Ludhewala Waraich': 'Ladhewala Waraich'}
# GeoNames has two same-name rows; pick the one matching the real city.
PICK = {'Sahiwal': (30.66595, 73.10186), 'Bahawalnagar': (29.99835, 73.25272)}
# Hand-curated boxes (south,west,north,east) that shipped before this change.
LEGACY_BOX = {
    'Attock': (33.70, 72.10, 34.05, 72.55), 'Lahore': (31.30, 74.00, 31.75, 74.55),
    'Rawalpindi': (33.45, 72.75, 33.80, 73.20), 'Multan': (29.90, 71.25, 30.30, 71.65),
    'Sahiwal': (30.55, 72.95, 30.80, 73.20), 'Faisalabad': (31.20, 72.85, 31.65, 73.25),
    'Gujranwala': (32.05, 74.05, 32.30, 74.35)}
# Not part of the 81-city list but offered by the old picker; centres are the
# values already in the repo (facility_finder_screen.dart cityCenter()).
LEGACY_EXTRA = [
    ('islamabad', 'Islamabad', 33.6844, 73.0479, (33.55, 72.85, 33.85, 73.25)),
    ('murree', 'Murree', 33.9070, 73.3943, (33.80, 73.30, 34.10, 73.60))]

def norm(s):
    return re.sub(r'[^a-z]', '', unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode().lower())

def half_km(pop):
    for limit, km in ((3_000_000, 25), (1_000_000, 18), (500_000, 13), (250_000, 10), (100_000, 7)):
        if pop >= limit: return km
    return 5

def box(lat, lon, km):
    dlat = km / 111.32
    dlon = km / (111.32 * math.cos(math.radians(lat)))
    return (round(lat - dlat, 4), round(lon - dlon, 4), round(lat + dlat, 4), round(lon + dlon, 4))

def load_candidates():
    import geonamescache
    cand = []
    for v in geonamescache.GeonamesCache().get_cities().values():
        if v['countrycode'] == 'PK':
            cand.append(dict(gid=v['geonameid'], name=v['name'], alts=v['alternatenames'], lat=v['latitude'],
                             lon=v['longitude'], pop=v['population'], adm=v['admin1code'], src=0))
    atc = os.environ.get('ATC_PATH')
    if atc:
        js = 'console.log(JSON.stringify(require(%s).filter(x=>x.country==="PK")))' % json.dumps(atc)
        for x in json.loads(subprocess.check_output(['node', '-e', js])):
            cand.append(dict(gid=x['cityId'], name=x['name'], alts=[x['altName']] if x['altName'] else [],
                             lat=x['loc']['coordinates'][1], lon=x['loc']['coordinates'][0], pop=x['population'],
                             adm=x['adminCode'], src=1))
    return cand

def main():
    text = SRC.read_text(encoding='utf8')
    cities = re.findall(r"id: '([^']+)',\s*name: '([^']+)',\s*urduName: '[^']*',\s*district: '[^']+',\s*region: '[^']+',\s*population2023: (\d+)", text)
    assert len(cities) == 81 and len({c[0] for c in cities}) == 81, 'expected 81 unique cities'
    cand = load_candidates()
    overrides = {o['id']: o for o in json.loads(OVERRIDES.read_text())} if OVERRIDES.exists() else {}
    rows, unresolved = [], []
    for cid, name, pop in cities:
        pop = int(pop)
        match = src = gname = None; gid = None
        if cid in overrides:
            o = overrides[cid]; lat, lon = o['lat'], o['lon']; match, src, gname = 'override', o['source'], o.get('note', name)
        else:
            target = VARIANT.get(name, name)
            c = [v for v in cand if v['adm'] == '04' and norm(v['name']) == norm(target)]
            match = 'variant' if name in VARIANT else 'exact'
            if not c:
                c = [v for v in cand if v['adm'] == '04' and any(norm(a) == norm(target) for a in v['alts'])]
                match = 'alias'
            if name in PICK:
                c = [v for v in c if abs(v['lat'] - PICK[name][0]) < 1e-4 and abs(v['lon'] - PICK[name][1]) < 1e-4]
                match = 'exactDisambiguated'
            if not c:
                unresolved.append(cid); continue
            v = sorted(c, key=lambda v: (v['src'], -v['pop']))[0]
            lat, lon, gid, gname, src = round(v['lat'], 5), round(v['lon'], 5), v['gid'], v['name'], 'GeoNames'
        assert 27.5 < lat < 34.2 and 69.0 < lon < 75.6, (cid, lat, lon)
        if name in LEGACY_BOX:
            b, method = LEGACY_BOX[name], 'legacyCurated'
            assert b[0] <= lat <= b[2] and b[1] <= lon <= b[3], name
        else:
            b, method = box(lat, lon, half_km(pop)), 'populationTier'
        rows.append((cid, name, lat, lon, b, gid, gname, match, method, src))
    for cid, name, lat, lon, b in LEGACY_EXTRA:
        rows.append((cid, name, lat, lon, b, None, name, 'legacyRepo', 'legacyCurated', 'repo-legacy'))
    L = ['// GENERATED by tool/city_geo/generate_city_geo.py - do not edit by hand.',
         '// Centres come from GeoNames (or reviewed overrides). Boxes are Overpass',
         '// search windows, not administrative boundaries.',
         "import 'punjab_city_geo.dart';", '', 'const List<CityGeo> kPunjabCityGeo = [']
    for cid, name, lat, lon, b, gid, gname, match, method, src in rows:
        L.append("  CityGeo(id: '%s', name: '%s', latitude: %s, longitude: %s, bounds: GeoBounds(south: %s, west: %s, north: %s, east: %s), geonamesId: %s, matchedName: '%s', match: CityGeoMatch.%s, boundsMethod: CityGeoBoundsMethod.%s, source: '%s')," % (
            cid, name.replace("'", "\\'"), lat, lon, b[0], b[1], b[2], b[3], gid if gid else 'null', (gname or name).replace("'", "\\'"), match, method, src))
    L += ['];', '', '/// Dataset city ids with no verified coordinates yet (see city_geo_overrides.json).',
          'const List<String> kUnresolvedCityIds = [' + ', '.join("'%s'" % u for u in unresolved) + '];', '']
    OUT.write_text('\n'.join(L), encoding='utf8')
    print('resolved %d/81, unresolved %d: %s' % (81 - len(unresolved), len(unresolved), unresolved))

if __name__ == '__main__':
    sys.exit(main())
