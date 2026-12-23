# Security model

What curtilage trusts, what it doesn't, who might attack it, and how each attack is met. Report problems privately, as [SECURITY.md](../SECURITY.md) explains.

## What it does that matters

- **Downloads** public map data over HTTPS: Geofabrik's region index and shapefiles, Overture's catalogue and file index, and, when opted in, Microsoft's footprint tiles.
- **Runs the DuckDB CLI**, an external program, with SQL it builds. DuckDB reads Parquet files (local, in a bucket, or Overture's) and installs its `spatial` and `httpfs` extensions.
- **Parses untrusted input**: your pin files, and all map data.
- **Writes** GeoJSON, CSV, KML and an HTML preview, files under `--out`, and a cache folder of built regions.

The benchmark's tools (in the repository, not the gem) reach two more kinds of host, and never from generation or any `curtilage` command:

- **The labelling page** (`rake benchmark:label_page`) shows public-domain aerial imagery from USGS The National Map, `imagery.nationalmap.gov` (NAIP photos) and `basemap.nationalmap.gov` (cached tiles). Opening it sends USGS the area of each site viewed. Its Content-Security-Policy allows images from those two hosts only, and the page's own inline code (Leaflet is bundled, `benchmark/vendor/`) by hash; nothing else loads. `LABEL_IMAGERY=off` builds it with no imagery at all (`img-src 'none'`), drawing the cached map data instead; for a private benchmark folder that is the default, and `ALLOW_IMAGERY=1` turns USGS on.
- **`rake benchmark:gallery`** fetches one public-domain snapshot per public benchmark site from `imagery.nationalmap.gov` (sending USGS each site's area once), checks it is a JPEG under 3 MB, and stores it next to the page, so the published gallery itself loads nothing from anywhere (its policy allows images from its own folder only).
- **`rake benchmark:parcels`** asks each state's parcel service (listed in `benchmark/parcels.rb`) for the parcel under each public benchmark site, sending it the site's location. It refuses a private benchmark folder, keeps only the geometry, and caches it under `data/` (never committed).

## Trust boundaries

| Input | Trusted? | How it's handled |
|---|---|---|
| Your Ruby calls | The caller is trusted, the values are checked | Unknown options raise; numeric options are range-checked; pins are checked before use in SQL. |
| Pin files (CSV, GeoJSON, NDJSON) | No | Capped at 50 MB and 100,000 pins; fields and ids at 10,000 characters, rows at 1,000 columns, JSON nesting at 20, all enforced while reading; must be UTF-8 without NUL bytes; CSV parsed by a strict quoted-field reader; every pin checked as finite plain decimals in range. |
| Map data (Geofabrik, Overture, Microsoft, your own catalogue files) | No | At most 20,000 features per pin and 5,000 vertices per ring; empty, self-intersecting or invalid geometry dropped; names and ids escaped in every output; DuckDB output capped at 200 MB; values from map data never become SQL. |
| The DuckDB binary (`CURTILAGE_DUCKDB`, or `duckdb` on the `PATH`) | **Yes**: trusted configuration | It runs with your user's rights. Point it only at a DuckDB you installed. `curtilage doctor` shows which one runs. |
| DuckDB's extensions | Through DuckDB's signature checks | Installed from DuckDB's repository on first use, or with `CURTILAGE_OFFLINE=1` only loaded from a pre-populated folder (the Docker image ships one). The gem never turns signature checks off or allows unsigned extensions (a test checks every SQL it builds). `doctor` and each build's metadata record the versions loaded. |
| DuckDB's community `h3` extension (`--h3`) | Through DuckDB's signature checks, one step down | Opt-in: installed only when H3 is asked for, from DuckDB's community repository, built and signed by DuckDB from third-party code. No other path loads it. |
| `setup_sql:` (lookup option) | **Yes** | Passed to DuckDB as written, for statements such as `CREATE SECRET`. Never fill it from untrusted input. |
| Environment variables (`CURTILAGE_*`) and `Curtilage.configure` | **Yes**: configuration | Values that reach SQL are quoted (`DuckDB.quote`) or converted to numbers first. |
| Catalogue folders and bucket URLs | The location is configuration; the files are map data | Paths and URLs are quoted in SQL; what they contain is treated like any map data. |
| The cache folder | Only if nobody else can write to it | DuckDB reads its Parquet files and the gem trusts its metadata. By default it's `~/.cache/curtilage` (or under `$XDG_CACHE_HOME`). A new cache folder is created `0700`; one another user owns, or everyone can write to, is refused. Each built file's size and SHA256 are recorded; a missing or wrong-sized file is rebuilt, and `curtilage doctor --verify DIR` checks the hashes. |
| `curtilage serve` requests | No (and anyone who can reach the port) | Listens on 127.0.0.1 unless `--host`; an optional bearer token (from an environment variable, compared in constant time); body (1 MB), headers (16 KB), pins (100), time (120 s, and 10 s to send the whole request) and concurrency (4) capped; only generation options accepted per request, never data sources, paths or SQL; pins checked like any input; errors carry a message, never a stack trace; no CORS unless configured, and requests from any other web page refused (403, by their `Origin` header); pins logged only with `--log-pins`. Plain HTTP: TLS is a reverse proxy's job. |
| Parcels you supply (`parcels:`) | No: map data | GeoJSON capped at 100 MB and read near the pins only; GeoParquet read through DuckDB with the path quoted; each parcel parsed like map data. |
| Upstream hosts | No | HTTPS with certificate checks, to a fixed list of hosts; no redirects followed; sizes capped while streaming. |

## Who might attack, and the defences

**A poisoned map-data file** (vandalised OSM data, a compromised mirror or bucket). Oversized and invalid geometry is dropped and counts are capped, so a file can't exhaust memory through the gem's own parsing; text from map data is escaped wherever it's written; nothing from map data is placed into SQL (Overture file links are accepted only from Overture's own bucket, and quoted). What's left: bugs in DuckDB or its extensions when reading a crafted Parquet file or shapefile, and wrong but plausible geometry, which validation, flags and review are there to catch.

**A malicious input file** (a pin list from someone else). Size, pin-count and nesting caps; a strict CSV reader; pins must be numbers in range. Outputs are made safe for where they're opened: CSV cells a spreadsheet would run as a formula get a leading `'`, the preview escapes all text, KML escapes all text, and GeoJSON is written by a JSON library.

**A shared cache on a multi-user machine.** Another user who can write to the cache folder could replace a built region with a crafted one. The gem creates its cache folder `0700` and refuses one that another user owns or everyone can write to; a group-writable folder is your call. Recorded sizes catch a truncated or swapped file on use, and `doctor --verify` checks every SHA256.

**A compromised upstream release.** Downloads go only to the listed hosts over HTTPS. Builds read only the shapefiles in Geofabrik's zips (GDAL's shapefile driver alone), so a member in another format can't make GDAL read local files or fetch URLs. Overture's file links are accepted only as whole paths in its bucket. Geofabrik publishes no checksums, so a build checks each file's zip CRC, which catches corruption but not deliberate tampering, and records every downloaded file's size and SHA256 in the region's metadata: a later build of the same dated extract warns if anything changed. The DuckDB binary and its extensions come from DuckDB: install DuckDB from a source you trust.

**Hostile configuration** (environment variables, `setup_sql:`, the DuckDB path). Configuration is trusted by design: whoever sets it already controls what runs. Files that would change a run behind the gem's back are ignored: DuckDB runs with `-init /dev/null` (no `~/.duckdbrc`) and curl with `--disable` (no `~/.curlrc`). It's documented here so nobody fills it from untrusted input.

**A slow or hostile client of the HTTP server** (`curtilage serve`). It binds to `127.0.0.1` unless told otherwise and caps what a request can cost (the table above). The whole request, head and body, must arrive within 10 s of the first byte being awaited, so a client sending a byte at a time can't hold one of the four slots for long. There is no rate limit per client: put it behind a proxy that limits rates if untrusted clients can reach it.

## Defences in the code

- **Pins**: every entry point goes through `Validation.pin`: two finite plain decimal numbers, in range.
- **SQL**: text values go through `DuckDB.quote`, which also refuses line breaks and NUL bytes (the DuckDB CLI treats a line starting with `.` as its own command); numbers through `Float()`/`Integer()`; pins through `Validation.pin`; `memory_limit` must match a size pattern and `threads` must be 1 to 64. `test/sql_safety_test.rb` pushes crafted values through each path into SQL.
- **DuckDB runs** (`DuckDB.capture`): each in its own process group, stopped with everything it started if the caller is interrupted (Ctrl-C) or after a timeout (600 s for lookups, 3600 s for builds); output read as it arrives and DuckDB stopped once it passes the cap; lookups and Overture reads capped at 1 GB of memory; error messages stripped of the query excerpt DuckDB quotes, which can hold the box around a pin.
- **Commands**: every external program (DuckDB, `curl` when installed, `git` in the benchmark) runs through `Open3`, `system` or `IO.popen` with an argument list, never a shell string.
- **Downloads** (`Download`): only `ALLOWED_HOSTS`; HTTPS only (`curl --proto =https`); no redirects followed; size capped while streaming; a body shorter than its declared length, or an index that doesn't parse, is retried rather than used; written to a `.part` file, renamed only when complete and removed if the download fails or is interrupted; transient failures retried three times.
- **Temporary folders**: created with `Dir.mktmpdir` (unique, private) and removed afterwards, including `curtilage build`'s work folder when `--work` isn't given; never a fixed name in a shared `/tmp`.
- **Zip extraction** (`ZipRange`): only plain file names (no folders, so nothing can be written outside the target, and no symlinks are created); at most 1,000 entries; compressed size capped; the layers taken may inflate to at most 20 GB in all and no member by more than 200 times; inflated size must match the header; CRC-32 checked. A whole zip downloaded as a fallback is read the same way, from disk; no external `unzip` is used.
- **Atomic writes**: the cached region index, each region's metadata and the command line's `--out` files are written to a temporary name and renamed; an unreadable cached index is fetched again. `--out` refuses a symbolic link at the target.
- **Errors**: everything raised on purpose is a `Curtilage::Error`, or an `ArgumentError` for bad input.
- **Batches**: pins and options are checked before any data is fetched; at most 100,000 pins per call and 8 parallel builds; one site that raises during generation gets an `error` result instead of aborting the batch.
- **Output**: the preview escapes all text, drops Unicode direction controls from it, and carries a Content-Security-Policy that allows only its own inline style and script (by hash) and no loads at all, so a missed escape can't run script. CSV cells a spreadsheet would run as a formula (a leading `=`, `+`, `-`, `@`, `|` or `%`, full-width forms, after any whitespace) get a leading `'`, in every column; KML escapes all text; GeoJSON is written by a JSON library.
- **Fuzz tests** (`test/fuzz_test.rb`, plain Ruby, fixed seed): the CSV and GeoJSON readers, map-data parsing, geometry on degenerate input (repeated, lined-up and coincident points), validation, and generation near the poles and the antimeridian. `FUZZ_ITERATIONS=5000` runs a longer pass.
- **Docker**: the base image is pinned by digest; the DuckDB download is checked against a pinned SHA256; a multi-stage build leaves curl and unzip out of the image that runs; it runs as a non-root user, works offline and with a read-only root filesystem. CI builds it on every change and runs `doctor` inside it with no network.
- **CI and dependencies**: GitHub Actions pinned to commit SHAs with least-privilege permissions; CodeQL for Ruby; `bundler-audit` on the development gems; Dependabot for gems, actions and the base image. The gem itself has no runtime gem dependencies.

## Extension versions

DuckDB's extensions come from its own repository, signed, and their versions follow the DuckDB version. The gem doesn't pin the repository or an extension version: that would mean running an unsigned or custom repository, or holding back security fixes. To control exactly which extension binaries run, populate an extension folder once (`curtilage doctor`, or the Docker image) and run with `CURTILAGE_OFFLINE=1`: nothing is installed or downloaded after that, and the versions are recorded.

## Known gaps

One left from the 2026-11-26 review: a building with thousands of points on its convex outline still costs about a second (finding its minimum rectangle), so a site full of such buildings is slow but bounded by the caps above; simplifying an outline no longer grows with the square of its corners (a 5,000-corner building: 9 s to under 2 s). Releases are published by a workflow with trusted publishing and a signed provenance attestation for the gem ([releases](design/release-plan.md)); the Docker image isn't published. The HTTP server has no rate limit per client beyond its concurrency cap: put it behind a proxy that limits rates if it faces untrusted clients.


## Out of scope

The accuracy of OpenStreetMap or Overture data; whether a generated polygon matches the real property line (results are proposals for review); and denial of service by giving the gem a large but legitimate workload on your own machine.
