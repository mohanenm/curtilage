# curtilage

[![Gem Version](https://img.shields.io/gem/v/curtilage)](https://rubygems.org/gems/curtilage)

**Free lot outlines for any business, from open map data: the building and its parking, up to the sidewalk, with flags saying what to check.**

*Curtilage: the land immediately around a building, such as its yard, drive and lot.*

Give it a location; it gives back the site's **premises** (the building plus its own parking and driveways, stopping at the sidewalk along public roads, railways and the neighbours) and the building's outline, with review flags, a confidence score and every step explained in plain words. It reads OpenStreetMap and Overture data as needed, so there's nothing to host and nothing to draw. Where you have tax parcels, it can use them.

**How well it works.** On 24 held-out sites in 24 states, the premises took in 80% of the labelled points that should be inside and 6.6% of those that should stay out. A 50 m circle takes in as many inside points (80%) and over three times as many outside ones (23%). Results are weakest where the pin is off the business or the building or lot is shared, and every test set is small. [How it compares](#how-it-compares).

<p align="center">
<img src="https://raw.githubusercontent.com/mohanenm/curtilage/main/docs/images/compare-circle.jpg" width="49%" alt="A 50 m circle round a gas station's pin, taking in the road, neighbouring houses and part of the next lot">
<img src="https://raw.githubusercontent.com/mohanenm/curtilage/main/docs/images/compare-curtilage.jpg" width="49%" alt="curtilage's outline of the same gas station: its building, canopy and forecourt, short of the road and the houses">
</p>

*A Massachusetts gas station from the benchmark, the tuning site closest to the median score. Of the points labelled on its lot, the circle takes in all 19, and 19 of the 23 that aren't the site's; curtilage takes in 15 and none. USGS aerial imagery (public domain); outline from OpenStreetMap data, © OpenStreetMap contributors (ODbL). More sites, failures included, in the [gallery](https://mohanenm.github.io/curtilage/gallery/); every business in one county on the [map](https://mohanenm.github.io/curtilage/map/), and in parts of [Denver](https://mohanenm.github.io/curtilage/map/denver/) and [Austin](https://mohanenm.github.io/curtilage/map/austin/).*

## Try it

The pin below is a public store from the [benchmark](benchmark/sites.geojson). With Docker (it builds the image from this repository, a few minutes the first time):

```sh
docker build -t curtilage https://github.com/mohanenm/curtilage.git && docker run --rm curtilage generate --pin -75.71809,39.46075
```

Ruby (`gem install curtilage`, Ruby 3.2 or newer, plus the [DuckDB CLI](https://duckdb.org/docs/installation/) 1.4 LTS or 2.0; `curtilage doctor` checks the setup):

```ruby
require "curtilage"

result = Curtilage.premises([-75.71809, 39.46075])   # [lng, lat]
result.ok?          # true when it passed validation
result.ring         # the premises polygon, [[lng, lat], ...]
result.store_ring   # the building's outline, inside the premises
result.flags        # anything a person should check, e.g. [:near_houses]
result.explanation  # each step, in words
result.to_geojson   # ready to draw or save, with the attribution to show
```

From the shell, a file of pins (`lng`, `lat` and an optional `id` column):

```sh
curtilage generate --in sites.csv --out premises.csv    # CSV, GeoJSON, NDJSON, KML, GeoParquet, GeoPackage or FlatGeobuf out
curtilage preview --in sites.csv                        # a page with a map of each site, to check by eye
```

Any other language, through the HTTP API (`curtilage serve`, or `docker run --rm -p 127.0.0.1:8754:8754 curtilage serve --host 0.0.0.0`):

```sh
curl -s localhost:8754/premises -d '{"pins": [[-75.71809, 39.46075]]}'   # a GeoJSON FeatureCollection
```

Map data is fetched as needed; there's no other setup. Every option, flag and command is in the [reference](docs/reference.md).

## Who it's for

- **Site selection and real estate:** lot area, street frontage and driveway entrances for every candidate site, e.g. all pharmacies in a state from `curtilage places`; with your county's parcels, the paved ground inside them too ([QGIS](docs/recipes/qgis.md)).
- **Research:** a documented, rule-based method you can rerun and cite, with a public benchmark of labelled sites, its held-out results and a gallery of results on aerial imagery, failures included ([benchmark](benchmark/README.md)).
- **Open data:** polygons under the ODbL, with the attribution carried in every output, and a task list of businesses whose building is missing from OpenStreetMap (`curtilage missing-buildings`).
- **Location analytics:** visits counted inside the lot rather than within a radius ([DuckDB](docs/recipes/duckdb.md), [GeoPandas](docs/recipes/geopandas.md), [PostGIS](docs/recipes/postgis.md)).
- **Geofencing, pickup and delivery:** arrival on site rather than nearby, optional approach and pickup zones, and drop-off areas that stop at the street ([arrival](docs/recipes/arrival.md), [geofence server](docs/recipes/geofence-server.md), [platforms](docs/recipes/geofence-platforms.md), [mobile circles](docs/recipes/mobile-circles.md), [Rails](docs/recipes/rails.md)).

**What to expect.** Results are drafts for review, not property lines. They're usually good when the pin is on or near the business's own building with its own lot, and weakest for one store in a large shared building and for lots shared with other stores, where the map doesn't say how the lot divides. Confidence gives a rough review order, not a reason to skip a flagged result. [Known limitations](#known-limitations).

## How it compares

Scored on the public benchmark's labelled points: the share of points that should be inside that are / of points that should stay out (roads, sidewalks, neighbours' buildings and lots, homes) that are taken in anyway. The held-out sites (two sets, of 16 and 8, in states with no tuning sites, labelled without results on screen and scored only in release checks) are the fair comparison; the 7 validation sites hold the hardest cases; the 25 tuning sites flatter curtilage. Figures from the 0.11.0 release check.

| | Held-out, 24 | Validation, 7 | Tuning, 25 | Cost and effort | Licence of the polygons |
|---|---|---|---|---|---|
| curtilage | 80% / 6.6% | 47% / 17.1% | 73% / 12.3% | Free; review the flagged sites | ODbL |
| 50 m circle round the pin | 80% / 23% | 47% / 14% | 62% / 37% | Free | Yours |
| 75 m circle | 94% / 51% | 76% / 33% | 81% / 58% | Free | Yours |
| Building grown 20 m, trimmed at public roads (`method: :building`) | not measured | 43% / 13.2% | 47% / 9.8% | Free | ODbL |
| Tax parcel | not measured | 73% / 8.1% (6 sites) | 63% / 14% (23 sites) | Free in some counties, paid elsewhere; collecting each county | Varies by county |
| Building outline only | not measured | 4% / 6% | 5% / 4% (23 sites) | Free | ODbL |

Hand-drawing and paid POI polygon datasets weren't scored. Counting only what every use case agrees on (building, own parking, drive-through, forecourt and entrances in; roads, neighbours and homes out), curtilage scores 85% / 3.4% held-out, 60% / 8.9% validation and 90% / 1.3% tuning.

Where it loses: on the validation sites (a pin in the road, a 28,000 m2 building, large shared buildings) a 50 m circle scores about the same, a published tax parcel does better, and the building grown 20 m catches nearly as much (43% against 47%) while taking in less (13.2% against 17.1%). On the tuning sites the rules catch 73% against its 47%. curtilage starts from the building at the pin, so a pin off the business costs it more than it costs a circle, and the held-out sets hold few such pins. The "out" points sit at each lot's edge, so these are shares of points, not of ground; one person made the labels; the sets are small enough that a few points' difference is noise ([95% intervals](benchmark/README.md#how-sure-the-numbers-are)).

A [regional check](benchmark/regional/README.md) also scores the defaults against official survey-grade polygons in Washington DC, Denver and six Connecticut towns. On the 105 DC sites whose lot can be put down to the business, 27% of premises take in more than 10 m2 of official road, against 99% of 50 m circles; on a sample of 351 others (shared lots and buildings, pins away from a building), 54%. Where you have parcels, `parcel_mode: :grow` catches more of the lot on the benchmark ([benchmark](benchmark/README.md#parcels)).

**Status:** 0.11, rule-based; the API may change before 1.0. Experimental options (`parcel_mode: :grow`, `shared_checks`, `entrances: :all`, `alleys: :out`) are off by default.

## How it works

1. **Data.** Buildings, parking lots, roads, footpaths and railways from OpenStreetMap, picked automatically (`source: :auto`, the default): scattered pins are read in place from Overture Maps' release (about 5-10 s per area, nothing downloaded); many pins in one region, or a region already cached, get a Geofabrik build (1-5 minutes per US state, kept in `~/.cache/curtilage` for a month, then instant). Or force one (`source: :geofabrik` or `:overture`), or use your own prebuilt files (`curtilage build`).
2. **Generate.** Start from the building at the pin (a pin on a fuel or drive-through canopy means the shop beside it) and grow its rectangle 30 m toward its lot, then:
   - stop at the sidewalk along public roads where it's mapped, otherwise half a typical road width short of the centreline (by road class), and at railways;
   - take in the site's mapped parking (a lot shared with a few buildings is claimed whole; a shopping-centre lot is split by nearest building, flagged `shared_lot`), parking garages, canopies, and driveways to the street;
   - stop short of neighbouring buildings, halfway to a house behind the site, and at the edge of another business's mapped lot;
   - fall back to the building's rectangle plus a margin if that fails validation.
3. **Validate.** Reject or flag polygons that are unsafe to use: pin outside, unclosed, self-intersecting, too far from the pin, an implausible size. The store zone always sits inside the premises.

It's rule-based: no machine learning in the method. Coordinates are `[lng, lat]` throughout, as in GeoJSON.

## Usage

```ruby
pins = [[-80.0, 35.0], [-80.1, 35.2]]
results = Curtilage.generate_many(pins)                       # data picked automatically
results = Curtilage.generate_many(pins, source: :geofabrik)   # always build regions: most private, slower
results = Curtilage.generate_many(pins, preset: :arrival, scope: :centre, entrances: :all, snap_m: 30)
                                     # arrival: up to the kerb, whole centres and their entrances (docs/recipes/arrival.md)
```

- Styles: `preset: :whole_lot` (default), `:arrival`, `:tight` (building plus a small margin) or `:centre` (the whole shopping centre). Every rule's distance is an option ([reference](docs/reference.md#generation-options)).
- Each result also holds `pin_quality`, `confidence`, `details` (building, parking and an estimate of spaces, street frontage, driveway entrances), optional `approach_ring` and `pickup_ring` zones for arrival detection, `buffered(15)`, `to_wkt` and the `attribution` to show ([reference](docs/reference.md#result)).
- Built ahead of time, for instant lookups: `curtilage build tennessee`, then `catalogue: Curtilage::Catalogue.from_dir(".")`. Files can also live in a bucket.
- No pin list? `curtilage places --region virginia --category pharmacy` lists matching Overture places as pins.
- Fix the few bad sites once with `--corrections fixed.geojson`; after a data refresh, `curtilage diff` lists the sites whose premises changed.
- `curtilage preview` writes a page with a map of each site drawn from the map data (it loads nothing from the internet), with filters for flagged and invalid sites. The [gallery](https://mohanenm.github.io/curtilage/gallery/) is that page for the benchmark sites, over aerial imagery.
- Docker, without Ruby: `docker run --rm -v "$PWD:/work" -v curtilage-cache:/cache curtilage generate --in sites.csv --out premises.csv`.
- Recipes for PostGIS, geofences, QGIS, DuckDB, GeoPandas and Rails: [docs/recipes](docs/recipes/README.md). The flags, the HTTP API, speed and every option: [reference](docs/reference.md).

## Known limitations

**Results are proposals for review, not survey-grade property lines.** They're only as good as what's mapped near the site. Check results flagged `store_may_be_unit`, `large_building`, `shared_lot`, `building_not_under_pin`, `fallback` or `ml_footprint` first, then the lowest-confidence ones. Don't take a missing flag as a clean bill: in the regional check, `shared_lot` fired on 22% of sites whose parcel holds another business, against 17% of standalone sites, because it needs the car park mapped in OpenStreetMap; `store_may_be_unit` is the more reliable sign (32% against 5%). A store on a plaza needs a look whatever its flags.

| What goes wrong | Flag | What helps |
|---|---|---|
| **The building isn't in OpenStreetMap** (about 3-8% of sites tested): nothing is generated. | (no premises) | Overture reads fall back to its machine-learned footprints (`ml_footprint`); with Geofabrik builds, `buildings: :osm_or_ml` and `--ml-footprints microsoft`. `curtilage missing-buildings` lists them for mappers. |
| **A pin geocoded onto the street** pulls the premises toward the road, since they always hold the pin. | `building_not_under_pin`, `crosses_road` | `snap_m: 30` first moves a pin that isn't on a building 1 m inside the nearest one within 30 m (flag `pin_moved`). In the regional check, on the sites whose lot is shared or unclear, it cut road leak in DC from 52% to 47%, Denver 38% to 33%, Austin 23% to 20% and Connecticut 9% to 8%, and lost the whole building at 8 of about 2,700 sites. `result.pin` and the CSV's `lng`/`lat` are then the moved pin; the pin given is in `pin_quality[:moved_from]`. |
| **Premises fall short of the whole lot:** mostly parking shared with other stores, parking that isn't mapped, and lots running more than 60 m from the building. | `shared_lot` | `parcels:` with `parcel_mode: :grow`; `entrances: :all`; `scope: :centre` for a whole centre. |
| **A store that's one unit of a large building:** the store zone is the whole building, the premises its whole lot. | `store_may_be_unit`, `large_building` | `unit_m: 15` estimates the unit round the pin; `preset: :tight`. |
| **Shopping centres:** where a shared lot divides isn't in the map, and internal roads tagged as public streets cut a store off from its car park. | `shared_lot` | `parcels:`, `scope: :centre`, `candidates: 3`. |
| **Property lines aren't known.** Premises follow roads, railways and neighbours, not legal boundaries; open land behind a building is taken up to 30 m. | `near_houses` | `parcels:` clips to property lines you supply (flag `beyond_parcel`); `grow_m` smaller. |
| **Road widths are typical figures by road class**, so a wide road can still take a strip of kerbside lot. Where the sidewalk isn't mapped as its own path, the premises reach the kerb. | `crosses_road` | `road_offset_m` for a fixed offset. |
| **Default premises are convex**, so an L-shaped site gets a diagonal edge; **a neighbour sharing a wall** can't be cut off with a line and stays in. | `takes_in_building` (with `shared_checks`) | A correction. |
| **Sites spread over several buildings** (campuses): only the building at the pin counts. Sites within about 100 m of the antimeridian get no polygon. | `small_building` | `candidates: 3`, or a correction. |

## Data licence

The code is MIT-licensed; the polygons are not. Every result is derived from [OpenStreetMap](https://www.openstreetmap.org/copyright) data under the [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/):

- **Credit OpenStreetMap wherever results are shown or shared**, and make clear the data is under the ODbL ([OSMF attribution guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines)). Every output carries what to credit (`attribution`).
- **Storing or publishing many results** can make a *derivative database*. If you use one publicly, the ODbL asks you to offer it under the ODbL too (section 4.4). A map image or other *produced work* needs a notice that it contains OpenStreetMap data (section 4.3).
- Overture data is also credited to the Overture Maps Foundation, and Overture's non-OSM buildings to their source. Microsoft's footprints are under [CDLA Permissive 2.0](https://cdla.dev/permissive-2-0/).
- The OSMF [community guidelines](https://osmfoundation.org/wiki/Licence/Community_Guidelines) cover the common cases. This section is a summary, not legal advice.

## Privacy

Pins never leave the machine as coordinates: they aren't put in any URL or request. What hosts can learn depends on the data source:

| When | Host | What it learns |
|---|---|---|
| Geofabrik build (`source: :geofabrik`, or `:auto` where 10+ pins share a region or it's cached) | `download.geofabrik.de` | Which region(s) you build. Not where in the region. |
| Overture read (`source: :overture`, or `:auto` for scattered pins) | Overture's catalogue and storage (Amazon S3) | Which files and parts of files are read: roughly where each pin is, to within a few km. |
| An `:auto` run, unless the cache folder holds a copy under a month old | `download.geofabrik.de` | That you ran it: the region index fetched is the same for everyone, and says nothing about the pins. |
| `curtilage places` | Overture's storage, and Geofabrik for `--region` | The box or region you search. No pins are involved. |
| Your own built files in a bucket | your bucket's host | The parts of files read: roughly where each pin is. |
| Microsoft footprints in a build (opt-in) | Microsoft's footprint host | Which tiles cover the region you build. |
| First run, or `curtilage doctor` | DuckDB's extension repository | Your DuckDB version and platform (the community one too for the opt-in `h3` extension). |

- The gem's own downloads go only to Geofabrik, Overture's catalogue and Microsoft's footprint host; anything else is refused.
- **For a sensitive list of locations, use `source: :geofabrik`** (or `CURTILAGE_SOURCE=geofabrik`). To guarantee nothing leaves the machine, set `CURTILAGE_OFFLINE=1` and use prebuilt files or a cache.
- A failed DuckDB query's error message can quote the box around a pin; it stays on your machine unless your app forwards errors.
- The benchmark tooling (not the gem) loads public-domain USGS imagery for the public sites and queries state parcel services; see [benchmark/README.md](benchmark/README.md). The threat model is in [docs/security.md](docs/security.md).

## Versioning

- The public API is what [docs/reference.md](docs/reference.md) documents: the Ruby methods and options, result fields, flags, errors, the command line, the NDJSON schema and the HTTP API. Anything else may change at any time.
- Until 1.0, a minor release may change the public API; every such change is listed under **Breaking** in [CHANGELOG.md](CHANGELOG.md), with how to update. Rule improvements can change the polygons a release produces; the changelog says when.
- 1.0 needs the API unchanged across two minor releases, every held-out site's results published with each release, a fix rate measured on real use, and the licence notes reviewed.

## This repository

- Development: `bin/setup`, then `bundle exec rake` (tests and RuboCop) and `bundle exec rake benchmark`. No Ruby gem dependencies; DuckDB through its CLI. See [CONTRIBUTING.md](CONTRIBUTING.md) for the layout, the rules for changing the rules, and how to report a bad polygon.
- Downloaded and built files are OSM-derived data and are never committed. The repository never contains real site locations, private data or credentials; tests and examples use made-up coordinates.
- Security issues: [SECURITY.md](SECURITY.md). Code of conduct: [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md); [governance](GOVERNANCE.md).
