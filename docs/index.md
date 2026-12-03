# curtilage

Free lot outlines for any business, from open map data: the building and its parking, up to the sidewalk, with flags saying what to check. From OpenStreetMap and Overture.

- [Gallery](gallery/): the public benchmark sites (all but the held-out ones) over public-domain USGS aerial snapshots, with their premises, zones, flags and steps, and what their labels say each got wrong.
- [Maps](map/): every business in Arlington County, Virginia (7,146 places), drawn with the default settings over OpenStreetMap, coloured by whether outlines overlap or take in another business's building. Also [south-east Denver](map/denver/) (6,311 places) and [north Austin](map/austin/) (7,851), which add where outlines take in official road or sidewalk from the city's surface map.
- [Reference](reference.md): every option, flag and command.
- [Recipes](recipes/README.md): [arrival detection](recipes/arrival.md), PostGIS, QGIS, GeoPandas, DuckDB, geofences, Rails.
- [Security](security.md) and the [HTTP API spec](openapi.yaml).
- [Benchmark](https://github.com/mohanenm/curtilage/blob/main/benchmark/README.md), [source code](https://github.com/mohanenm/curtilage) and the [gem](https://rubygems.org/gems/curtilage).

Results are derived from OpenStreetMap data, © OpenStreetMap contributors, under the [ODbL](https://opendatacommons.org/licenses/odbl/1-0/) ([what that means for you](https://github.com/mohanenm/curtilage#data-licence)).
