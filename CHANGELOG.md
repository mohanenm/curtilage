# Changelog

## [Unreleased]

### Breaking

- `Catalogue.from_dir` raises `ArgumentError` for a missing folder or one with no region files. Before, every site came back "no premises" (a cache lost at a restart looked like missing buildings). It also refuses a region file whose `parquet` isn't a plain file name, which could point outside the folder or bucket.
- `CURTILAGE_OFFLINE` takes `1`, `true`, `yes`, `0`, `false`, `no` or nothing; anything else raises. Before, `on` or `enabled` quietly left the network on. `offline` set in `configure` must be `true` or `false`.

### Changed

- `curtilage serve` no longer lists `--parcels` and `--parcel-mode`: it accepted them and ignored them.
- DuckDB runs with `-init /dev/null` and curl with `--disable`, so `~/.duckdbrc` and `~/.curlrc` can't change a run (turn off certificate checks, say, or add output that breaks parsing).
- Builds read Geofabrik's layers with GDAL's shapefile driver only: a zip member in another format (a VRT) could read local files or fetch URLs.
- Overture file links must be whole paths in Overture's bucket, not just start with it: on DuckDB 1.4, `?s3_endpoint=` on a link could send reads elsewhere.
- One feature's parts count toward the 20,000-feature cap. A multipolygon of 20,000 parts near a pin took 90-220 s to generate.

### Fixed

- `preset: :tight` with `candidates:` turned every site into an error (`unknown option(s): method`).
- `lookup: { setup_sql: "CREATE SECRET ..." }` broke every lookup from built files: the row `CREATE SECRET` prints reached the JSON output. Its output is now discarded, as for Overture reads.
- Parcels from GeoParquet are read 500 pins at a time and in halves past the output cap, like map data, and take `lookup: { max_output: }`. A dense batch failed whole.
- A cached region built without ML footprints was reused for up to a month by calls asking for them (`data: { ml_footprints: "microsoft" }`). It's rebuilt.
- `--resume` with CSV: a run killed before its first chunk left an empty part, and the resumed file had no header; ids starting `-`, `@`, `=` or `+` (written with a guard quote) were never matched, so those sites ran again and appeared twice; and the exit code and "N of M ok" counted only the sites run this time.
- A corrected ring with invalid coordinates was kept on the result: KML wrote it out raw (an injected element) and other formats crashed. It's dropped, and the result isn't `ok?`.
- The run's `.part` file followed a symlink planted at its name, writing results wherever it pointed. It's refused.
- `preview` accepted `--simplify` and `--h3` and ignored them; it applies them now.
- The command line wrote its messages with `Kernel#warn`, so `RUBYOPT=-W0` hid every error and progress line.
- `generate --help` showed a stray `- reads standard input` line and `--in` without `FILE`.
- The tests read `CURTILAGE_` settings from the shell (`CURTILAGE_SOURCE`, `CURTILAGE_BENCHMARK_DIR`, ...), so a shell set up for a private benchmark failed them. They're cleared first.

## [0.13.0] - 2026-12-14

Release check: the held-out sets (24 sites), default view, 80.2% caught, 6.6% taken in (set 2 76.9% / 7.6%, set 3 87.0% / 4.6%); core 84.9%, 3.4%: the same as 0.12.0. Default results don't change; only `scope: :centre` results do.

### Changed

- `scope: :centre`: a centre found from its aisles (where OpenStreetMap maps the lot only as service roads) also takes in the mapped parking beside them, as far as the aisles are followed (150 m). Before, it was outlined round the aisle strips and the shops only, and cut across car parks between them. Benchmark, with the arrival call, arrival view: validation 78.4% / 17.7% to 80.3% / 17.7% (one site, 21 to 25 points caught), tuning unchanged in caught, 17.6% to 17.9% taken in. Regional check (DC, Austin): within a point everywhere. Clipping the parking to the aisles' reach keeps a centre from growing past `centre_max_m2` (without it one tuning site fell back to the store's share). Filling wider gaps between aisles (12 m instead of 6) was tried and not kept: 1-2 points more of everything in, 1-2 points more road leak. A test checks a traced centre takes in a lot beside its aisle.
- `scope: :centre`: a lot the store shares with one or two other businesses (not a centre) stays whole: those businesses no longer cut it off 1 m short of their buildings, which dropped the parking past them. Homes still do. Results change only with `scope: :centre`. With the arrival call (`preset: :arrival, scope: :centre, entrances: :all, snap_m: 30`): benchmark arrival view, tuning 80.2% / 15.8% to 81.9% / 17.6%, validation 66.5% / 14.1% to 78.4% / 17.7% (in caught / out taken in); centre view, validation 69.8% / 4.7% to 80.2% / 5.2%. Regional check, sites with everything in: DC clear 77% to 80%, unclear 60% to 61%, Austin clear 62% to 64%, unclear 31% to 33%; sites with over 10 m2 of a neighbour's ground DC clear 73% to 78%, Austin clear 81% to 83%; road leak about 1 point more. Making lots shared with one or two businesses into centres was tried first and lost ground (tuning arrival view 80.2% to 79.4% and 72.9%). A test checks the lot stays whole and a home still cuts it.

## [0.12.0] - 2026-12-05

Release check: the held-out sets (24 sites), default view, 80.2% caught, 6.6% taken in (set 2 76.9% / 7.6%, set 3 87.0% / 4.6%); core 84.9%, 3.4%: the same as 0.11.0. The building grown 20 m and trimmed at public roads, scored for the first time: 64.5% / 4.9%. A 50 m circle: 80% / 23%, as before.

Default premises change only where Overture's long footpaths are judged in pieces (below). On-demand builds are now kept in `~/.cache/curtilage` by default; `CURTILAGE_CACHE_DIR=""` keeps the old temporary folders. With `scope: :centre`, centres now take in their entrances.

### Added

- `Result#problem_code` (`"error"`, `"no_data"`, `"no_premises"`, `"invalid"`, or `nil` when ok) and `Result#pin_given` (the pin as given; with `snap_m:`, `pin` is the moved one). GeoJSON and NDJSON premises gain `pin` (the pin as given), `problem` and `problem_code`, so an app can match results to its sites and branch on a code. Existing fields are unchanged; the output schema lists the new ones. A test checks them on an unusable result and a snapped one.
- Benchmark: `benchmark:wobble` moves each scored site's pin 5, 10 and 20 m toward eight compass points and scores the runs on the labels, with the share that kept the unmoved pin's building. Default view, tuning: 73% / 11.8% unmoved, 71% / 13.3% at 10 m (same building 93%), 64% / 14.3% at 20 m (80%); validation 47% / 17.1% to 46% / 16.7% at 20 m (86%).

### Fixed

- `--simplify` validated the simplified outline with the default limits, ignoring a profile's `validation:` limits, so a big store allowed by the profile came back `too_large`. A test runs the command line with a profile and `--simplify`. `--preset` help now lists `arrival`.
- `lookup: { setup_sql: }` now runs for Overture reads too, after `httpfs` loads, as the reference says (for example `SET http_proxy` behind a proxy). It was dropped there, so Overture reads couldn't go through a proxy. Anything it prints is discarded, so a `CREATE SECRET` can't corrupt the output. Tests check it arrives and comes after `httpfs`.
- `snap_m:`: a pin exactly on a building's wall or corner was moved to the building's centre (10 m off in a test) instead of 1 m inside, because there was no direction from the pin to the wall. It now heads 1 m toward the centre. A test covers a wall and a corner.
- With `snap_m:` and `candidates:`, candidates gave the snapped pin as `moved_from` instead of the pin given. A test checks they name the pin given.
- `lookup:` options `memory_limit:`, `timeout:` and `max_output:` now reach Overture reads (`source: :overture`, and `:auto` for scattered pins), as the reference says. They were dropped there, so those reads always ran with the 1 GB memory cap, the configured timeout and the 200 MB output cap. Lookups from built files and Geofabrik builds were not affected. A test checks the options arrive.
- `curtilage serve` with `source: :auto`: a request that hit the time limit while a Geofabrik build was running deleted the build's temporary folder under it. The request now waits for the build to finish before its folder is removed; failed Overture reads already did. A test times a call out while a stub build runs.

### Security

- `curtilage serve` refuses requests a web page sends (any with an `Origin` header) unless they come from `--cors-origin`. Before, any page open in a browser could post pins to a server on 127.0.0.1 and make it fetch map data, though it couldn't read the reply. Programs such as curl send no `Origin` and are unaffected.

### Changed

- `scope: :centre`: a whole centre now takes in its own driveways to the street, as a site's lot does, and with `entrances: :all` every entrance its aisles lead to. Before, the centre's outline was returned before the entrance step, so its entrances were left out. Results change only with `scope: :centre`. Regional check, official driveway entrances inside, with `preset: :arrival`, `snap_m: 30` and `entrances: :all`: DC clear sites 44% to 60%, unclear 17% to 28%; Austin clear 21% to 47%, unclear 20% to 43%. The cost: sites with over 10 m2 of official road 1-3 points more, a few points fewer of the found entrances right (DC clear 61% to 53%), and in Austin "everything in" 3-4 points lower. Benchmark arrival view, tuning 78.5% / 15.8% to 80.2% / 15.8%, validation 69.3% / 14.1% to 66.5% / 14.1% (in caught / out taken in). A test checks a centre takes in its driveway.
- Docs: an [arrival recipe](docs/recipes/arrival.md): the call (`preset: :arrival, scope: :centre, entrances: :all, snap_m: 30`), how it measures, what to store, the flags to check, and treating one GPS fix inside as not yet an arrival.
- Docs: the README's limitations table covers pins geocoded onto the street and `snap_m: 30`, with its regional-check numbers and what it does to `result.pin`.
- When no building is within reach of the pin, `problem` says how far the nearest one is (up to 100 m) and which `snap_m` reaches it, e.g. "the nearest is 42 m away: if the pin is on the street, try snap_m: 50". In a national sample of 1,840 places, 97 failed this way; 69 had a building 30-60 m away and 57 pins lay within 15 m of a public road. Raising the default reach to 60 m was tried and not kept: on the benchmark it changed 2 of 42 sites, gained nothing and took in 7 more outside points at one.
- On-demand builds are kept in `~/.cache/curtilage` (or `$XDG_CACHE_HOME/curtilage`) by default and reused for a month, instead of a temporary folder deleted after each run. A state took 1-5 minutes to build on every run; now only the first, at 30 MB (DC) to 1.2 GB (Texas) of disk per state. A cached region is also built from for later scattered pins, so the same pin gives the same result alone or in a batch once its region is cached, and the Geofabrik region index is no longer downloaded each run. `CURTILAGE_CACHE_DIR=""` (or `c.cache_dir = nil`) gives the old behaviour; a home folder nothing can be written to falls back to it.
- Benchmark: `benchmark:circles` also scores the building grown 20 m and trimmed at public roads (`method: :building`), the simplest outline the rules should beat. Default view, in caught / out taken in: tuning 47% / 9.8% (curtilage 73% / 12.3%), validation 43% / 13.2% (curtilage 47% / 17.1%); core view tuning 58% / 0.6%, validation 54% / 7.2%. In the README's comparison table.
- Docs: the README's privacy table lists the Geofabrik region index that every `:auto` run downloads unless a cache folder holds a recent copy.
- Docs: two more maps of every business, south-east Denver (6,311 places, 1,255 sites) and north Austin (7,851, 1,790), drawn with the 0.11.0 defaults. They add layers for where outlines take in official road (21% and 26% of sites over 10 m2) or sidewalk (3% and 10%), from DRCOG's and the City of Austin's surface maps shrunk 2 m.
- The sidewalk rule judges footpaths in pieces of about 40 m instead of whole. Overture joins footpaths into long segments that turn off the street, which failed the test as a whole where OpenStreetMap's shorter ways passed, so Overture reads leaked onto the road more. Regional check, share of clear sites with more than 10 m2 on official road, Overture reads: DC 31% to 29%, Denver 36% to 32%, Connecticut 9% both; Geofabrik builds: DC 27% both, Denver 34% to 31%, Connecticut 8% both (unclear sites: DC 54% to 52%, Connecticut 11% to 9%). Everything in: Denver 72% to 70%, Connecticut 58% to 57%. Benchmark: tuning out taken in 12.3% to 11.8%, in caught 72.9% to 72.7% (one entrance point where a driveway crosses the sidewalk), validation unchanged.
- Docs: the README is shortened from about 7,250 words to 2,800. The flags table and speed figures now live only in the reference, the file layout in CONTRIBUTING.md, and the parcel-mode and private-set figures in the benchmark README. The comparison table's tax-parcel validation figure is corrected to the 0.11 run (73% / 8.1%; it showed 63% / 7%).
- Docs: the README says how far to trust `shared_lot`. In the regional check it fired on 22% of sites whose parcel holds another business, against 17% of standalone sites, since it needs the car park mapped; `store_may_be_unit` fired on 32% against 5%.

## [0.11.0] - 2026-11-29

Release check: the held-out sets (24 sites), default view with the public sidewalk counted as out, 80.2% caught, 6.6% taken in (set 2 76.9% / 7.6%, set 3 87.0% / 4.6%); core 84.9%, 3.4%. At 0.10.0, with the sidewalk counted as in: 80.2% / 6.8%, core 84.9% / 3.6%. A 50 m circle: 80% / 23%, as before.

### Added

- `sidewalks:` (`:out` by default, `:keep`): the premises stop at the sidewalk instead of the kerb. A sidewalk is a footpath beside a public road, within 5 m of its kerb; the cut stays 1 m off the building's wall, and a cut that would reach more than 10 m into the premises is skipped (step `keep_sidewalk`). Regional check, clear sites, sidewalk kept against stopped at: DC (105) over 10 m2 on official road 34% to 27%, on sidewalk 43% to 34%, nothing out 20% to 24%, whole building inside 94% both; Denver (179, central and south-east) road 37% to 34%, sidewalk 21% to 12%, nothing out 17% to 19%, everything in 74% to 72%; six Connecticut towns (315) road 9% to 8%, everything in 59% to 58%. Of the ground removed, 95% (DC), 91% (Denver) and 82% (Connecticut) lies off the business's parcel; the business's own parking removed is 600 to 1,300 m2 per region, over 19 to 55 sites.
- `alleys: :out` (experimental, off by default): an alley bounds the premises like a public road. Overture reads only: Geofabrik's free shapefiles don't mark alleys. DC (Overture), clear sites: road 36% to 27%, nothing out 19% to 25%; with `sidewalks: :out`, road 22%, nothing out 27%. Benchmark: own parking, entrance and shared-parking points lost at 2 sites and nothing gained in the default view, so it stays off.
- Map data now carries footpaths (Overture's and Geofabrik's footways) and, from Overture, which service roads are alleys. Cached on-demand builds without them are rebuilt on next use; rebuild your own files and catalogues with `curtilage build`.
- `preset: :arrival`: the whole lot up to the kerb, sidewalk kept (the 0.10 default).

### Changed

- Default premises stop at the sidewalk instead of the kerb (`sidewalks: :out`); `preset: :arrival` gives the old behaviour. Benchmark default view now counts the public sidewalk as out, so its figures aren't comparable with 0.10's. Under the new view, old defaults against new: tuning 73.3% in caught / 13.8% out taken in to 72.9% / 12.3% (of 32 labelled sites, 4 better, none worse), validation unchanged at 47.4% / 17.1%; core view tuning 90.3% to 89.7% in caught, out unchanged at 1.3%. The loss is one entrance and one own-parking point at a gas station whose driveway mouth crosses the sidewalk. The arrival view scores `preset: :arrival` and is unchanged.

## [0.10.0] - 2026-11-27

Release check: the held-out sets (24 sites) score the same as in 0.9.0 (default view 80.2% caught, 6.8% taken in; core 84.9%, 3.6%).

### Breaking

- Removed `neighbour_cut: :notch` (experimental, off by default since 0.6.0; default results don't change): in the DC regional check, fewer premises took in nothing that should stay out (17% against 20%) and more reached onto the road (42% against 34%). Two other experimental options, `method: :partition` and `touching_neighbours: :cut`, were added and removed during this release cycle and never shipped.

### Added

- `pin_quality.warnings`: `second_building` (another building nearly as close as the nearest) or `reach_limit` (the nearest building about `building_max_distance_m` away, either side), where a pin moved 3 m could give a different result. On the 42 tuning and validation sites, the 5 warned are exactly the 5 whose building or validity changes when the pin moves 3 m. A new confidence factor, `steady_pin` (0.10), is met when there's no warning; validation sites, confidence against error (Spearman), -0.67 to -0.82.
- Flag `crosses_road`: the premises hold 5 m or more of a public road's centreline. It happens when the pin is on the road or across it from its building, which keeps both sides; the step now says which. Benchmark polygons unchanged; one site (a pin on the road) newly flagged.
- README images: a 50 m circle and curtilage's outline over USGS imagery at the benchmark's median tuning site, and part of Arlington, Virginia, drawn with every business's outline. The website has the whole county as an interactive map (`docs/map/`), over OpenStreetMap or USGS imagery.
- `shared_checks` also flags `takes_in_building`: the premises hold the centre of another building that isn't a canopy or car park.
- Public benchmark: spot-check of held-out set 2 (80 points): the second labeller gave the same kind for 65% of points, and put 85% of those it answered on the same side of the default view (`benchmark/spot_checks.md`).
- Public benchmark: a regional check against official planimetric data (`benchmark/regional/`, sources and terms in its README). `benchmark:regional:fetch` downloads whole layers from DC GIS (CC BY 4.0), keeping each feature's class and geometry only; `benchmark:regional:sites` sorts Overture places into clear sites (one official building, a parcel with no other business, parking or driveway on it) and unclear ones. DC: 124 clear, 3,966 unclear.
- Regional check: `benchmark:regional:run` scores curtilage and baselines (50 m and 75 m circles, the building alone, the parcel alone) against the official polygons (building, own pavement, road, sidewalk and neighbour leak, structures, entrances), with a 2 m alignment tolerance; `benchmark:regional:table` puts runs side by side.
- Regional check: `benchmark:regional:options` runs each option that might change results on this data, alone. Denver (DRCOG planimetrics and Denver parcels, CC BY 3.0) and six Connecticut towns (2023 impervious surface, aggregate results only) added as sources.
- Public benchmark: `benchmark:intervals` gives 95% intervals by resampling sites, for a run and for the difference between two runs; `benchmark/README.md` says what label noise and sample size mean for comparisons. Tuning, default view: 73.3% in caught (61.9 to 84.3), 6.0% out taken in (2.0 to 10.9).

### Changed

- Docs: the accuracy claims restated. The README reports the regional check's 105 clear DC sites and a sample of 351 others side by side (road leak 34% and 58%, nothing out 20% and 12%), with the 2 m allowance and the sites left out; held-out sets are described as labelled without results on screen, corrected once (set 2) and scored a few times with the rules frozen, not "blind and scored once"; the benchmark's outside figures are called shares of labelled points; the 164 private sites are said to have judged rule changes.
- Docs: confidence is described as uncalibrated. On the benchmark it no longer orders sites by error (rank correlation +0.12 on the tuning sites, -0.67 on the 7 validation sites, with or without `shared_checks`), so the "twice the errors" and `shared_checks` claims are withdrawn.

### Fixed

- Simplifying a store outline no longer takes time growing with the square of its corners: a 5,000-corner building took 9 s to generate, now under 2 s. Results are identical (same corners dropped, ties included).
- Taking in the lot no longer shrinks the premises. A road beyond the first trim could cut the lot's fence along a line back through ground already held, and which road did depended on the pin: one tuning site lost 60% of its premises when its pin moved 3 m east. Pins moved 3 m (42 sites, 8 directions): results changing a lot with the same building 3 to 0, all changes 17 to 14. Benchmark: one site gains 132 m2; no labelled point changes.
- Overture reads split a batch whose output passes the 200 MB cap into halves, down to one site, as reads of built files already did; a dense batch no longer fails the whole call.
- Lookups in built files no longer stop in dense cities: a batch of pins whose DuckDB output passed the 200 MB cap stopped the whole run (seen with 500 pins in Washington DC). It is now read again in halves, down to one pin; only a single pin over the cap still fails, as `Curtilage::OutputTooLarge`.
- Profiles and the HTTP API accept every option whose value is a name (`entrances`, `parcel_mode` and the rest), not only the first few: given as text, they failed the option check.
- `benchmark:parcel_modes` no longer runs the removed `parcel_mode: :start`.
- `curtilage serve` gives a request 10 s in all to arrive, not 10 s between reads: a client sending a byte every few seconds could hold one of the four slots for hours.
- Overture data files are read only from the `overturemaps-us-west-2` bucket the catalogue names, not any bucket whose name starts `overturemaps-`.

## [0.9.1] - 2026-11-25

Default results are unchanged from 0.9.0.

### Added

- Releases are published by a GitHub Actions workflow on a version tag, after tests and an approval step: RubyGems trusted publishing (no stored API key) and a signed provenance attestation for the gem, checkable with `gh attestation verify` (`docs/design/release-plan.md`, SECURITY.md).
- Public benchmark: a spot-check of held-out labels. `benchmark:spot_check_sample` draws a seeded sample of 5 hand-placed points per site from a sealed held-out set, handed out under shuffled numbers without their kinds, with USGS imagery; `benchmark:spot_check_score` gives a second labeller's agreement with the sealed labels. Set 3, checked by a separate AI process from imagery: the same kind for 78% of 40 points, and the same side of the default view for 92% of those it answered (`benchmark/spot_checks.md`).
- Public benchmark: `rake "benchmark:log_corrections[REASON,CHECKED,yes]"` logs uncommitted label corrections in `benchmark/corrections.csv`, each with its effect on the default and core views; it refuses held-out sites and needs the review sample to have been looked at.

### Changed

- README, the documentation site's landing page and the gem's summary describe curtilage as free lot outlines for any business, lead with the held-out comparison against circles, and list site selection, research and open data first. The version badge reads RubyGems live.

## [0.9.0] - 2026-11-25

Default results are unchanged from 0.8.0.

### Breaking

- `lot_split:` is removed (it was experimental). `:voronoi` changed no result on the public benchmark; shared lots are split as `:square` did, which is unchanged. Drop the option from your calls.
- `parcel_mode: :start` is removed (it was experimental). On the benchmark's tuning and validation sites it scored below the rules without parcels; use `parcel_mode: :grow`, or the default `:clip`.

### Added

- Public benchmark: a third held-out set of 8 sites in 8 more states, labelled blind and sealed, drawn to keep pins that are off the business; and two tuning sites whose map point is off the business. The release check reports each held-out set and all of them together, and `benchmark:circles` scores 50 m and 75 m circles round the pin the same way. `benchmark/README.md` says how the labels were made.

### Changed

- README: release check results on all 24 held-out sites. Default view: 80% of "in" points caught and 6.8% of "out" points taken in, against 80% and 23% for a 50 m circle; the set of 16 scored 77% and 7.8%, the set of 8 87% and 4.6%. The Known limitations section opens with where results are usually good and what to check first.
- Docs: what confidence is good for, measured on the benchmark. The least confident third of results had about twice the errors of the most confident third (26% against 14% of points wrong), but the score doesn't single out individual bad results (rank correlation -0.14); check flagged results whatever their score. The reference says how to review lowest confidence first.

### Fixed

- `docs/schema/site-v1.json` allows corrections: `method` and `provenance.data.source` can be `manual` (a corrected site used to fail validation against the schema).
- The gallery covers every tuning and validation site; it had left out the 7 validation sites.
- Public benchmark: `benchmark:gallery` refuses to run with the held-out variable set, so held-out sites can't reach the public gallery; a held-out release check reports a held-out set on its own only when every set has at least 5 sites, and keeps no per-kind counts for held-out groups.

## [0.8.0] - 2026-11-25

Default results are unchanged from 0.7.0; the new options are experimental and off by default.

### Added

- `parcel_mode:` (`--parcel-mode`), with parcels you supply: `:clip` (the default, as before) clips to the building's parcel; `:grow` adds the mapped parking and service roads inside the site's parcels to the premises; `:start` begins from the site's parcels and trims them with the usual rules. The site's parcels cover buildings on several parcels and lots split over parcels; a parcel that also holds two or more other businesses' buildings is only a limit (flag `shared_parcel`). On the benchmark's tuning and validation sites, `:grow` caught 73% and 63% of "in" points (71% and 47% without parcels) and took in 6.8% and 16.7% of "out" points (6.5% and 14.5%).
- `shared_checks: true` (`--shared-checks`): large and shared buildings flagged, scored and explained as estimates. `store_may_be_unit` skips building types that normally have one occupant and covers buildings joined to others; `shared_lot` also covers a claimed lot touching two other buildings; those count for more in the confidence score; the explanation starts with an "Estimate: ..." line. The premises don't change. Confidence's rank correlation with error went from -0.06 to -0.40 on the tuning sites and from -0.36 to -0.41 on the held-out sites.
- Public benchmark: site roles (tuning, validation, held-out) and 16 new held-out sites in 16 more states, labelled blind and sealed (a SHA256 manifest checked by a test). A release check (`CURTILAGE_BENCHMARK_HOLDOUT=1 CURTILAGE_RELEASE_CHECK=1`) scores every role side by side, totals only. New tasks: `benchmark:diagnose` (causes of wrong points), `benchmark:parcel_modes`, `benchmark:flags` (do flags and confidence track errors), `benchmark:review_sample` (the four outcomes on imagery); a corrections log (`benchmark/corrections.csv`); `benchmark:parcels` also fetches the parcels within 120 m of each site. The parcel services' published terms are listed in `benchmark/README.md`.

### Changed

- README: the comparison table shows the 16 held-out sites beside the 7 validation and 23 tuning sites. At the release check (0.7.0 rules, default view) the held-out sites score 77% of "in" points caught and 7.8% of "out" points taken in, against 76% and 29% for a 50 m circle around the pin; the Status says where curtilage still loses.
- Public benchmark: the seven sites held out until 0.7.0 are validation sites. Two of the new held-out sites were replaced before labelling, as their Overture points were off the business (logged in `benchmark/holdout_replacements.md`), and some held-out parking labels were corrected before any result was seen (logged there too).
- Labelling page: quick USGS cached tiles are drawn under the sharper NAIP photos, so every site shows imagery while the photos load.

### Fixed

- Parcels are cut to a 1 km square round the pin when loaded. A parcel kilometres across with thousands of corners had made a site take 17 s with parcels supplied; it now takes about 0.1 s, with the same result.
- Docs: `curtilage serve --port` in the reference, the download retry in the security notes, the gallery's imagery on the Pages landing page.

## [0.7.0] - 2026-11-24

### Added

- `scope: :centre` finds centres whose lot OSM maps only as aisles: the service roads joined to the site's (within 150 m, not alleys behind homes), when three or more businesses front them, outlined round those strips and buildings rather than as a convex hull. On 24 unseen public sites rated by eye with the arrival settings, sites accepted as they are went from 14 to 19 (none got worse).
- `centre_max_m2` (default 50,000 m2): with `scope: :centre`, a bigger centre (a regional mall) keeps the site's own share instead, flagged `large_centre`.
- `Preview.html(backgrounds:, background_credit:)`: an image per site drawn under its map, from the page's own folder only. The gallery uses it to draw every site over a public-domain USGS aerial snapshot, fetched once when it's built and stored with the page, so the published page still loads nothing from anywhere.
- `CONTRIBUTING.md` (setup, tests, the benchmark, the no-real-site-data rule, how to report a bad polygon), issue templates (bad polygon, bug, feature request) and a pull request checklist, a code of conduct (Contributor Covenant 2.1) and a governance note. The README's Versioning section lists what 1.0 waits for.

### Changed

- `scope: :centre` never counts homes as part of a centre, and needs three or more businesses besides the site: a lot shared only with houses is no longer mapped as a "shopping centre".
- README: held-out results on all 7 held-out sites (default view 47% of "in" points caught, 14.5% of "out" points taken in).
- Public benchmark: two held-out sites are replaced by new seeded random picks, as their Overture points were far from the business (no gas station within 45 m of `md-gas-station`; the store 160 m from `nc-pharmacy`'s): `md-gas-station-2` and `nc-pharmacy-2`.

### Fixed

- A download cut short in transit is retried instead of used: a body shorter than its declared length is a network hiccup, and the Geofabrik region index, Overture's catalogue and Overture's file index are checked whole (they must parse, or be complete Parquet) before they're trusted. A truncated region index used to fail the run with "unreadable Geofabrik region index".
- `SECURITY.md` and `docs/security.md` name the HTTP API, the benchmark tooling's hosts and NDJSON input.

## [0.6.0] - 2026-11-24

Benchmark numbers below were measured on the labels as they stood at each change; the README has the current totals.

### Added

- Public benchmark: 30 new public sites in seven more states (28 seeded random picks, a quarter held out for a final check and never scored with the rest; 2 with buildings missing from OSM), labels for most of them, a **core** view that counts only what every use case agrees on, label kinds `centre_building` and `centre_entrance`, and each site's tax parcel from its state's parcel service as an independent baseline (`rake benchmark:parcels`). A missed entrance now counts as a missed point, not a failed site, and the benchmark generates with `buildings: :osm_or_ml`, as Overture reads do for users.
- Labelling page: Leaflet bundled, a Content-Security-Policy allowing images from the two USGS hosts only, a no-imagery mode (`LABEL_IMAGERY=off`, the default for a private benchmark folder), and each site's business shown. The gallery refuses any site that isn't in the public benchmark, and covers every public site but the held-out ones.
- `neighbour_cut: :notch` (experimental, off by default): cuts round a neighbouring building instead of straight across the premises, so a lot running past a neighbour keeps the part beyond it.

### Changed

- A lot counts as shared only with buildings within 5 m of it (`lot_share_reach_m`, new), not every building within 20 m (`parking_reach_m`, which still decides whether a lot is the site's). Buildings across an aisle or behind the lot no longer split it, so more of a site's own parking is taken in. On the public benchmark's labels: own-parking points caught 306 to 316 of 413, with no more far shared parking taken in. `lot_share_reach_m: 20` restores the old behaviour.
- Lots that OpenStreetMap maps only as service roads (aisles and driveways, no parking area drawn) are taken in: a 9 m strip either side of each service road near the building counts as parking (`aisle_m`, new; `aisle_m: nil` turns it off). On the public benchmark's labels: own-parking points caught 316 to 335 of 413, the share of uncontested "in" points caught 67.5% to 70.9%, with no more roads, homes, neighbours' lots or far shared parking taken in.
- A pin on a canopy (fuel pumps or a drive-through roof, mapped as `building=roof`) now means the building beside it, within 15 m: that's the store, and the canopy part of its lot. The shop was treated as a neighbour, so a fuel station's premises stopped short of its own forecourt.
- Premises reach closer to the kerb: the half road widths by class are measured on the public benchmark's labels instead of guessed, and set halfway back toward the old figures, as OSM centrelines are often off-centre. Trunk 10 to 8.5 m, primary 9 to 7.5, secondary 8 to 7, tertiary 7 to 6, residential 5 to 4.5. Entrances caught on the labels went from 21 to 26 of 65, with one road point of 329 taken in.
- Premises stop at the edge of mapped parking that isn't the site's (another business's lot), as they stop short of a neighbour's building; the cut never removes the site's own claimed lot. A store takes a share of a shared lot only when it fronts it (within `lot_share_reach_m`), not across an aisle or a planting strip. On the public benchmark's labels, neighbours' lot points taken in fell from 18 of 75 to 12.
- New flag `shared_lot` when a lot shared with other buildings is split between them (where it really divides isn't in the map), and a matching confidence factor `own_lot` (weight 0.10).
- Faster: the driveway search measures only the roads near each driveway. Median time per site on the benchmark 25 ms to 17 ms without aisle strips, 32 ms with them (results unchanged).

## [0.5.0] - 2026-11-23

### Added

- A gallery of the public benchmark sites (`docs/gallery/index.html`, `rake benchmark:gallery`): each site's premises, zones, flags and steps, with what its labels say it got wrong. `Preview.html` takes `notes:`, a line of text per site.
- `curtilage missing-buildings`: sites where OpenStreetMap has no building near the pin, as GeoJSON points for mappers (`--maproulette` for MapRoulette's line-by-line format). Uses OSM buildings only; site ids only with `--with-ids`. `Curtilage::MissingBuildings` in Ruby.
- H3 cells: `--h3 RES` / `Curtilage::H3.cover(results, res)` lists the cells each premises touches, in every output, through DuckDB's community `h3` extension (opt-in; installed only when used; published for DuckDB 1.4 LTS at the time of writing).
- `Curtilage.point_in_premises?(ring, point)`: the geofence check on a stored ring.
- `curtilage serve`: an HTTP API (`POST /premises`, `GET /health`, `GET /version`) on the standard library, spec in `docs/openapi.yaml`. Binds 127.0.0.1 unless `--host`; optional bearer token from an environment variable; body, pin, time and concurrency limits; no CORS unless configured; pins never logged unless `--log-pins`. The Docker image exposes 8754 with a health check.
- GeoParquet, GeoPackage and FlatGeobuf output (`--out FILE.parquet|.gpkg|.fgb`, or `--format`), written through DuckDB with attribution and provenance as columns; `--resume` works for them.
- Geofence shapes: `Result#enclosing_circle` and `#fit_circle` (also in GeoJSON/NDJSON properties and new CSV columns), and `Result#simplified(max)` / `--simplify N`, which never drops the pin or store zone.
- `entrances: :all` (experimental, off by default): follows the mapped service roads from the lot to every entrance on a public road and adds a corridor along each, up to the kerb. The premises are then usually not convex. On the public benchmark's labels it takes in 12 of 24 labelled entrances (5 by default) without taking in more of what should stay out.
- Parcels you supply (`parcels:` on `generate_many`, `--parcels FILE`, or `"parcel"` features): premises are clipped to the building's parcel, keeping the site's parking where it clearly runs past it (flag `beyond_parcel`). GeoJSON or GeoParquet, local or at a URL; nothing is fetched on its own.
- `unit_m:` (off by default): the store zone of a large, shared building estimated as that much of its frontage round the pin (flag `unit_estimated`).
- `buildings: :osm_or_ml`: machine-learned footprints only when OpenStreetMap has no building under or near the pin, so every other site is exactly as with `:osm`. The "no building" hint now suggests it.
- `lot_split: :voronoi` (experimental, off by default): splits a shared lot by nearest building wall instead of cuts square to the building.
- `--entrances near|all` on the command line.
- The public benchmark scores labelled points per use case (views), with a labelling page; see `benchmark/LABELS.md`.

### Changed

- Sites read from Overture (`source: :overture`, and `:auto`'s scattered pins) now default to `buildings: :osm_or_ml`: where OpenStreetMap has no building near the pin, Overture's machine-learned footprints are used (flagged `ml_footprint`). Every site with an OSM building comes out as before. Pass `buildings: :osm` for the old behaviour.
- Everything that reads premises (store and pickup zones, `details`, `Audit`, `Diff`, `Result#buffered`) works on non-convex shapes. `Diff` compares a hand-drawn non-convex polygon exactly instead of by its convex outline. Convex results are unchanged.

## [0.4.0] - 2026-11-23

### Breaking

- Command-line exit codes: bad input and usage errors exit 2 (they exited 1, which now only means some sites failed), a missing DuckDB exits 3 and unavailable map data 4. `preview` exits 1 when some sites have no usable premises (it always exited 0), and prints its summary to standard error instead of standard output.

### Added

- Every result records its provenance (`Result#provenance`, the GeoJSON `provenance` property): gem version, data source and release (the Overture release, or each region's Geofabrik extract dates and ML footprints), every option after defaults, and a SHA256 of the map data used. CSV gains `gem_version`, `data_source`, `data_release` and `features_sha256` columns at the end; KML descriptions name the version and release. Outputs hold no timestamps, so the same inputs give the same output byte for byte.
- NDJSON in and out: `--format ndjson` writes one GeoJSON Feature per site per line, following a versioned JSON Schema (`docs/schema/site-v1.json`, shipped in the gem); `--in` reads NDJSON pins, and `--in -` reads them from standard input (`--in-format` picks another format).
- Documented exit codes for `generate`, `preview` and `build`: 0 ok, 1 some sites failed, 2 bad input or usage, 3 DuckDB missing, 4 map data unavailable, 70 unexpected error. `--quiet` and `--log-format json` for what goes to standard error. A missing DuckDB raises `Curtilage::DependencyError`.
- Every result has a confidence from 0 to 1 (`Result#confidence`) with the factors behind it (`Result#confidence_factors`): rule-based, each unmet factor (fallback used, pin off the building, no mapped parking, no road frontage, homes next door, ...) takes a documented weight off 1. It's in GeoJSON, NDJSON, CSV and KML; `curtilage generate --min-confidence N` leaves out results below N, and the preview can sort by it.
- Every result's explanation also comes as structured steps (`Result#steps`, `steps` in GeoJSON and NDJSON): step name, the option that set its distance, the map-data ids involved, the distance used, and the premises area before and after. The explanation gains one line where the lot is added, with the areas.
- Optional zones for arrival detection, nested with the premises: an approach zone (`approach_m:`, `--approach`, the premises grown by 150 m by default) and an estimated pickup zone (`pickup_m:`, `--pickup`, mapped parking within 25 m of the building, inside the premises). In every output format and the preview.
- Driveway entrances name the street they open onto (`details[:entrances]`, `Result#entrances`: point, street name and class, driveway id), shown in KML and on the preview. With a pickup zone, an estimated staging point (`Result#staging_point`) where a driver might wait.
- Pin quality on every result (`Result#pin_quality`: on a building, on a road, near a building or far, with the distance to the nearest building), and optional snapping (`snap_m:`, `--snap`): a pin off any building moves onto the nearest one, flagged `pin_moved`, so a geocoded pin on the street no longer pulls the premises toward the road.
- `curtilage places` and `Curtilage.places`: pins from Overture Maps places by category, brand or place id, in a region or box, as CSV, NDJSON or GeoJSON that `generate` reads. Each place names its sources and licences.
- `candidates: N` (`--candidates N`): for ambiguous sites, up to N other premises (another building near the pin, the whole shopping centre on a shared lot, the building rectangle when confidence is low), each a full result with its own confidence and flags, most confident first.
- Your own named profiles from a JSON or YAML file (`Curtilage::Profiles.load`, `--profiles FILE --preset NAME`): sets of generation options, optionally starting from a built-in preset, checked at load.
- Corrections: `corrections:` (`--corrections FILE`, matched by id; the gem's own output, edited, works) uses your polygons instead of generating, validated and marked manual (`method_name: :manual`, data source `manual`). `Formats.read_results` reads result files back.
- `curtilage diff OLD NEW` (`Curtilage::Diff`): compares two runs site by site (IoU, area change, ok, flags gained and lost, confidence) and marks sites that changed beyond a threshold for review, exiting 1 when any need it.
- Big batches from the command line: `curtilage generate` works in chunks of 500 sites, shows progress with an ETA on a terminal (`--progress` to force it), streams NDJSON and CSV so memory stays flat, and `--resume` carries on an interrupted run from where it stopped. Without `--cache-dir`, a region a run builds is shared by every chunk.
- The public benchmark has hand-drawn references for its ten sites (traced on public-domain USGS imagery) and a committed baseline (`benchmark/baseline.json`).
- A `precision:` option sets the decimal places of output coordinates (default 7, as before).
- `curtilage doctor` checks everything the gem needs outside Ruby with a fix for each problem (DuckDB version, with a warning outside the tested 1.4 and 2.0; extensions; the cache folder), and takes `--network` (are the map-data hosts reachable) and `--json`; it exits 1 when something's missing.
- A `validation:` option raises or lowers the validation limits for generated polygons (e.g. `{ max_area_error_m2: 300_000 }` for a big-box store's lot, which could only ever get the fallback before). The limits are documented in the reference.
- CSV output has an `attribution` column, and KML credits every source in the document's description.
- A "Data licence" section in the README and the reference: what the ODbL asks of results (attribution, derivative databases, produced works), with links.
- A "Privacy" section in the README: what each data source and mode reveals, and to which host.
- A public benchmark in the repository (not the gem): `rake benchmark` scores results against hand-drawn references, overall and per category, on a pinned Overture release, and `rake benchmark:compare` diffs two runs. It ships as a skeleton with placeholder sites.

### Changed

- Lookups in local built files are about three times faster (7 ms to 2 ms a pin): one scan joined to the pins' boxes instead of a scan per pin. Files in a bucket keep a scan per pin, so only the parts near each pin are read. New builds use smaller row groups (5,000 rows), which speeds up those reads; existing builds work as before.
- Reading map features is faster (8 ms to 6.6 ms a site): checking polygons for self-intersection sweeps edges in order instead of comparing every pair, with the same answers.
- Generation is faster with identical results: road trims no longer sample road segments too far from the building to matter. About five times on ordinary buildings (34 ms to 7 ms a site on 500 made-up pins), about 1.4 times on busy commercial sites (median 92 ms to 65 ms on a held-out set).
- Results no longer depend on the order map data arrives in (DuckDB promises no row order, so a re-run could give a different polygon on about a fifth of sites). Neighbouring buildings are now cut nearest first, and the input is sorted into one order before the rules run. Some polygons change: on a private held-out set, mean IoU against hand-drawn premises went from 0.469 to 0.466 (random input orders used to give 0.464-0.466).

### Security

- Downloads refuse any host but Geofabrik, Overture's catalogue and Microsoft's footprint host.
- One pin check for every entry point: coordinates must be finite plain decimals in range. Hexadecimal (`0x1A`) and underscores (`1_0`) used to be read as numbers from pin files and `--pin`, out-of-range values from files reached the results, and `Curtilage.generate` didn't check its pin. A bad `--pin` now gives a message instead of a stack trace.
- Pin files are refused up front if they aren't valid UTF-8 or contain NUL bytes, and capped as they're read (field length, columns, rows, GeoJSON features), so an oversized file fails early with a clear message.
- Generation options are range-checked (no negative or kilometre-scale distances, whole-number vertex counts), and an Overture `release:` must look like a release name (it goes into a URL path).
- DuckDB queries have a timeout (600 s for lookups and Overture reads, `CURTILAGE_DUCKDB_TIMEOUT` or `lookup: { timeout: }`; 3600 s for builds), after which DuckDB and anything it started are stopped. Output is read as it arrives and DuckDB is stopped once it passes the cap, instead of reading 200 MB before checking. Lookups and Overture reads cap DuckDB at 1 GB of memory (`lookup: { memory_limit: }`). Error messages no longer quote the failed query, which could include the box around a pin. `doctor` shows the path of the DuckDB binary it runs.
- The preview page carries a Content-Security-Policy that allows only its own inline style and script, by hash, and no loads, so a missed escape couldn't run script; Unicode direction controls are dropped from the names it shows.
- CSV output guards more ways a spreadsheet runs a cell as a formula: a leading `|` or `%`, full-width forms, and any of them after leading whitespace, in every column.
- `--out` files are written atomically, and a symbolic link at the target is refused before any work starts.
- Fuzz tests for the CSV and GeoJSON readers, map-data parsing, geometry on degenerate input, validation, and generation near the poles and the antimeridian (`FUZZ_ITERATIONS` for longer runs). They found no crash; sites on the antimeridian get no polygon (now a known limitation).
- Zip extraction caps what the layers may inflate to (20 GB in all, 200 times per member), and a whole zip downloaded when a server can't serve ranges gets the same name and size checks before `unzip`, which now drops folder paths.
- Builds record the size and SHA256 of every file they download in the region's metadata, and warn when a rebuild finds Geofabrik's file for the same date has changed.
- The cache folder is created readable only by you, and one that another user owns or everyone can write to is refused. Builds record their Parquet file's size and SHA256; a cached file that's missing or the wrong size is rebuilt (caches built by earlier versions rebuild once), and `curtilage doctor --verify DIR` checks every file's hash.
- Interrupting a run (Ctrl-C) stops DuckDB too; it has its own process group, so before this the caller waited for the query to finish. A failed or interrupted download leaves no `.part` file, and `curtilage build` without `--work` uses a private temporary folder instead of a fixed name in `/tmp`.
- Offline mode (`CURTILAGE_OFFLINE=1`): extensions are loaded but never installed, and downloads, Overture reads and bucket reads are refused. `doctor` prints the extension versions it loads, and builds record the DuckDB and `spatial` versions. A test checks that no SQL the gem builds relaxes extension signature checks. `curtilage build` reports errors as a message instead of a stack trace.
- `generate_many` checks every pin before fetching any data (a bad pin used to fail the batch after builds had run), takes at most 100,000 pins per call (`max_pins:`), refuses unknown `data:` options, and checks `parallel_builds` (1 to 8), `max_age_days` and `auto_build_min_pins`.
- In a batch, a site whose generation raises gets a result flagged `error` (with the error in its explanation) instead of aborting every other site; generation options are checked once, before any data is fetched.
- The Docker image pins its base image by digest, checks the DuckDB download against a pinned SHA256, leaves curl and unzip out of the image that runs, and works offline and with a read-only root filesystem. CI actions are pinned to commit SHAs; CodeQL and `bundler-audit` run in CI, and CI builds the image and runs it with no network.
- Downloads honour `HTTPS_PROXY` and `NO_PROXY` without `curl` too (Ruby's client read `http_proxy` instead).
- `unzip` is no longer needed: a zip downloaded whole (when a server can't serve byte ranges) is read by the gem itself, with the same name, size and CRC checks as range downloads.
- Text placed into DuckDB SQL (paths, bucket URLs, folders) may not contain line breaks or NUL bytes, `memory_limit` must look like `"400MB"`, and `threads` must be 1 to 64. Tests push crafted values through every path into SQL.

### Fixed

- Results from catalogues and Geofabrik builds carry the build's attribution, so builds with Microsoft footprints credit Microsoft (they credited only OpenStreetMap). Overture results that can use non-OSM buildings credit each source used.
- Microsoft's Global ML Building Footprints are under CDLA Permissive 2.0, not ODbL as the docs and build metadata said.

- Text is read as UTF-8 whatever the system locale. Under `LANG=C` (common in containers and cron jobs), a map feature with a non-ASCII name (such as "Café") made lookups raise an encoding error, and so did a data catalogue whose attribution contained `©`.
- Works with DuckDB 2.0 (what Homebrew installs) as well as 1.4: it renamed the extension folder setting and deprecated `s3_region` (both warned inside the JSON output), dropped the `->` lambda syntax and reads stored geometry as bytes (1.4 reads it as a geometry; a cast suits both). Run from an AI coding tool, DuckDB 2.0's "agent mode" is turned off for the gem's own calls, since it changes the output.
- No warning on Ruby 4.0, which removed the CGI library (only `cgi/escape` is loaded now). CI tests Ruby 4.0 too.
- Small downloads (region and file indexes) stop as soon as they pass their size cap, instead of after the whole response has arrived.
- Errors are `Curtilage::Error` (or `ArgumentError` for bad input) as documented: an unreadable catalogue file, a bad Geofabrik index or zip data that won't inflate used to surface as `JSON::ParserError`, `KeyError` or `Zlib::DataError`, and a pin containing `nil` as `TypeError`.
- The cached Geofabrik index and each region's `.json` are written atomically, and a cached index that can't be read is fetched again. A copy cut short (a killed process, a full disk) used to break every run until it aged out after a month.
- When one of several parallel builds fails, the others finish (and start no new region) before the error is raised; the temporary folder used to be deleted under builds still running. Download threads do the same, and failed threads no longer print to stderr.
- `Build.run` refuses a `date:` that isn't `YYMMDD` (it goes into a file name and URL).

## [0.3.0] - 2026-11-22

### Breaking

The API may change before 1.0; these changes need callers of 0.2.0 to adjust.

- Command line: `generate` output is now always one GeoJSON FeatureCollection, each feature with `properties.id`. Several pins used to print a JSON list, and one pin with `--no-store` a single Feature.
- Generation options are checked: a misspelt or unknown option raises `ArgumentError` instead of being silently ignored.
- `method: :box` and the `box_side_m` option are gone. The box was only a baseline for testing and crossed public roads on most sites.
- Internal helpers on `Curtilage` (such as `auto_plan`, `run_many`, `generate_one`) are private. Only what `docs/reference.md` documents is public API.

### Added

- Command line: `generate --in FILE` reads pins from a CSV (`lng`, `lat`, optional `id`) or GeoJSON, and `--out FILE` / `--format` write GeoJSON, CSV or KML.
- `curtilage preview` and `Curtilage::Preview.html`: an HTML page with a map of each site, drawn from its map data, to check results by eye: premises, store zone, the site's building and its neighbours, parking, roads, railways and driveway entrances, with a scale bar, the flags (explained on hover), the details and the step-by-step explanation. `--buffer METRES` also draws the premises grown by that much. Sites can be filtered (needs a look, not valid, by flag) and sorted (needs a look first, id, premises size). It loads nothing from the internet.
- `Result#details`: the building (id, name, type, area, footprint), mapped parking inside the premises and an estimate of spaces, street frontage, and where driveways meet the street.
- `Result#buffered(metres)` grows or shrinks the premises evenly (a geofence with a margin); `Result#to_wkt` and `#store_wkt`; `to_geojson(properties:)`.
- `Result#problem`: why a result isn't usable, in words ("no premises: no building within 30 m of the pin"); also in the preview, the KML description and a CSV column. When no building is near the pin, the explanation suggests `buildings: :osm_filled` (the usual cause is a building missing from OpenStreetMap).
- `Curtilage.building_at(pin)`: just the building at a pin.
- `Curtilage::Formats`: read pins from CSV or GeoJSON, write results as GeoJSON, CSV or KML, from Ruby.
- `Curtilage::Error`: the base of every error the gem raises, so one `rescue Curtilage::Error` catches them all. A missing DuckDB or `unzip` binary now says what to install instead of raising `Errno::ENOENT`.
- `Curtilage::FLAGS`: every review flag and what it asks a person to check.
- `generate_many(keep_features: true)` keeps each result's map data (`Result#features`); `data: { log: }` sends build progress somewhere other than standard error.
- A `Dockerfile` with the gem, DuckDB and its extensions.
- `Curtilage::Result` replaces `Curtilage::Generator::Result` (still available under the old name).

### Fixed

- With `parallel_builds` above 1, a batch could hang waiting for a region that another worker had already taken.
- Reusing one `Features` for several generations with different options could carry a "shared lot" decision from an earlier run into a later one.
- When Overture reads failed during an `:auto` run, the temporary build folder could be deleted while a build was still writing to it.
- Lookups of more than about 1,000 pins at once failed (DuckDB's query depth limit); built-file and Overture reads now go in batches of 500, and the 10,000-pin limit per call is gone.
- A pin standing near the street (closer to the road centreline than half the road's width) could fall outside the premises, which then failed validation. Road trims now stay clear of the pin as well as the building, and simplifying the premises always keeps the pin.

### Changed

- Premises edges beside straight roads stay square to the building instead of cutting diagonally across the lot. Each road's direction comes from its length-weighted mean heading (snapped square to the building within 10 degrees, was 5), and the lot grows as a box aligned with the building rather than the convex hull of building and parking. On 164 held-out sites, slanted road edges fell from 15 sites to 7 and valid results rose from 158 to 159.
- `:auto` runs its Geofabrik builds and Overture reads side by side instead of one after the other.
- `:auto` builds a region from 10 pins instead of 20 (`auto_build_min_pins`), from measured timings: Overture about 5.6 s a pin, a mid-size US state about 60-90 s to build. Fewer areas go to Overture as a result.
- README: test results on held-out sites, a "Known limitations" section, and clearer usage docs.

## [0.2.0] - 2026-11-22

- New default data source `:auto`: scattered pins are read from Overture Maps (seconds, nothing downloaded) and a Geofabrik region is built only once enough pins share it (`auto_build_min_pins`, 20) or it's already cached. A batch spread over many states no longer downloads a whole state per site. `:geofabrik` stays available for when only the region may be revealed. Results say which source they used.

- Downloads retry network hiccups (timeouts, dropped connections, server errors; 3 tries with backoff) instead of failing the build.
- Downloads use the `curl` command when it's installed, which streams several times faster than Ruby's HTTP client (`CURTILAGE_CURL=0` turns it off).
- On-demand builds can run several regions at once: `data: { parallel_builds: 2 }` (default 1, for 1 GB machines). Each build gets its own work folder.
- Builds record their region's outline (from Geofabrik's index), and a `Catalogue` uses it instead of the bounding box to decide which files cover a pin. A pin whose surroundings run into a region that isn't built is flagged `partial_data` instead of silently missing buildings.

## [0.1.0] - 2026-11-21

First release. What it does:

### Premises
- Grows the building's rectangle 30 m toward its lot, trims at public roads and railways, and claims the site's parking; falls back to the building rectangle plus a margin when that fails validation. Every result has a step-by-step explanation.
- Roads: stops half a typical road width short of the centreline (by road class), but always at least 3 m out from the building (`building_clearance_m`). Cuts follow each road's fitted direction beside the site, nearest road first, snapped square to the building within 5 degrees. Roads and railways in tunnels or on bridges are ignored.
- Railways at ground level bound the premises like roads.
- Neighbours: stops 3 m short of a neighbouring building, square to the building (halfway when the gap is narrower). Homes (typed in OSM, or untyped small buildings in a row) get the halfway split when the site is behind them (their back yard, judged by which way they face their street).
- Lot: mapped parking within 20 m of the building is the site's, up to the kerb and at most 60 m out. A lot shared with one or two other buildings is claimed whole (split halfway only with homes); a shopping-centre lot (three or more buildings) is split by nearest building. Parking garages, carports and canopies next to the building count as lot, and driveways linking the lot to a public road are taken in up to the kerb.
- When the pin isn't on a building, the nearest real building within 30 m is used, not a tiny canopy next to it.
- Presets: `:whole_lot` (default), `:tight` (building plus a small margin) and `:centre` (a store on a shared lot gets the whole shopping centre, flagged `shopping_centre`).

### Store zone
- `result.store_ring` is the building's OSM outline (any shape, at most 20 corners, never self-crossing), always inside the premises: the premises take in the whole building and the outline is clipped 5 cm inside them. `store_zone: false` turns it off.

### Flags and validation
- Flags, checked against reviewed sites: `near_houses`, `large_building` (over 5,000 m2), `small_building` (under 50 m2), `building_not_under_pin`, `store_may_be_unit` (over 1,500 m2), `shopping_centre`, `fallback`, `ml_footprint`, `no_data`.
- `Validation.check` errors on missing, unclosed, self-intersecting or swapped rings, a pin outside, vertices too far away, too many vertices, or an area over 100,000 m2; warns on small, large or off-centre polygons.
- `Audit.check` scores an existing polygon (crosses a road, covers a neighbour, differs from what would be generated).

### Data
- On demand: `generate_many(pins)` finds each pin's region in Geofabrik's index (worldwide), builds only those regions into a temporary folder or `cache_dir:` (reused for a month, locked so concurrent jobs build once) and cleans up.
- `source: :overture`: reads features in place from Overture Maps' latest release, using its file index and sharing reads between nearby pins; a silent network stall is retried once.
- `curtilage build REGION`: any US state or Geofabrik region path; downloads only the layers it uses with HTTP range requests (CRC-checked, full-file fallback), reads every part of split layers and multi-part regions (California), keeps building types, and builds with DuckDB capped at 400 MB and 1 thread. Writes `<region>.json` metadata beside the Parquet file.
- `Catalogue`, batch lookups (`Lookup.features_many`), Parquet read from `s3://`, `gs://` or `https://`.
- Optional machine-learned building footprints (Microsoft, ODbL): `--ml-footprints microsoft`, then `buildings: :osm_filled` or `:ml`. OSM only is the default.
- Map data is treated as untrusted: size and vertex caps, invalid geometry dropped and counted.

### Interface
- `Curtilage.premises(pin)` for one pin with no setup; `Curtilage.generate_many`, `Curtilage.generate`, `Result#to_geojson` (with attribution; `include_store: true` for both shapes).
- `Curtilage.configure` (or `CURTILAGE_*` environment variables) for the DuckDB path, cache folder and data source; DuckDB's extensions install themselves.
- Commands: `curtilage generate` (works with only `--pin`), `curtilage build`, `curtilage doctor`.
- `docs/reference.md` documents every option, setting, flag and command.
- MIT licence.
