# Arrival detection

Knowing a customer has arrived for pickup takes three layers:

| Layer | Shape | From |
|---|---|---|
| In the area | A circle round the site, 150-300 m | `result.approach_ring` (`approach_m:`), or `enclosing_circle` grown |
| On site | The premises: in a shopping centre, the whole centre | `result.ring` |
| At the store | A pickup spot | Not in open map data; `pickup_m:` gives an estimate |

## The call

```ruby
results = Curtilage.generate_many(pins, preset: :arrival, scope: :centre, entrances: :all, snap_m: 30,
                                         approach_m: 150)
```

- `preset: :arrival` keeps the sidewalk and stops at the kerb, so a car pulling in is on site as it crosses it.
- `scope: :centre` counts shared ground as on site: a lot shared with one or two other businesses stays whole, and a store on a shared shopping-centre lot gets the whole centre, with its own driveways to the street (flag `shopping_centre`): a customer parked anywhere in it has arrived. A centre over 50,000 m2 (a regional mall) keeps the store's own share instead (flag `large_centre`).
- `entrances: :all` follows the driveways from the lot (or the centre) to every place they meet a public road and takes each in, up to the kerb, so a car coming in by any entrance is on site as it turns in. Slower (about 0.3 s a site) and the outline isn't convex.
- `snap_m: 30` moves a pin geocoded onto the street onto the nearest building first, so the premises don't reach into the road to hold it (flag `pin_moved`). Without it, a pin on the near side of a road can put part of the carriageway on site, and drivers passing by "arrive".
- `approach_m: 150` adds the "in the area" zone, the premises grown 150 m.

How the call measures:

- Public benchmark, labelled points, arrival view (in caught / out taken in): tuning sites, `preset: :arrival` alone 73% / 9.3%, the call above 82% / 17.6%; validation sites 47% / 17.6% and 78% / 17.7%. The centre takes in more of where a customer could park; the cost is more ground that isn't the store's.
- Regional check, official driveway entrances inside the outline, clear sites: DC 47% with `preset: :arrival` alone, 60% with the call above; Austin 12% and 47%. Unclear sites (shared lots, units): DC 18% and 28%, Austin 12% and 43%.
- The cost there: more sites with over 10 m2 of official road inside (DC clear 34% to 48%, Austin 25% to 43%). That's why one fix inside isn't an arrival (below).
- In centres OpenStreetMap maps only as service roads, `entrances: :all` keeps the outline traced round the aisles, where without it the outline often falls back to a convex one that also covers parking between them. So in Austin it finds far more entrances (clear sites 6% to 48%) but holds everything a little less often (clear 65% to 64%, unclear 34% to 33%).
- A lot the store shares with one or two other businesses isn't a centre, but with `scope: :centre` it stays whole: the other businesses don't cut it off (homes still do). Regional check, sites with everything in: DC clear 77% to 80%, Austin clear 62% to 64%, unclear 31% to 33%; the cost is more of the neighbours' ground (DC clear 73% to 78% of sites with over 10 m2).

## What to store per site

- Your own site id and the pin you sent. With `snap_m:`, `result.pin` is the moved pin; GeoJSON and NDJSON give the pin as sent in `properties.pin` (`Result#pin_given`).
- `ring` (and `approach_ring`), `ok`, `problem_code`, `flags`, `confidence`, and `provenance` (gem version, data source and release), so you know which version made it.
- When to regenerate: after a data refresh (monthly is plenty). `curtilage diff OLD NEW` lists the sites whose premises changed, so you review only those.

## Checking a device

On a server, a point-in-polygon test on the stored ring (`Curtilage.point_in_premises?(ring, [lng, lat])`, PostGIS `ST_Contains`, Shapely, Turf). Phones take circles, not polygons, and only a few: use a circle to wake the app near the site ([mobile circles](mobile-circles.md)), then test the polygon.

Don't call one fix inside the premises an arrival. GPS is off by 5-20 m, more between buildings, so ask for two or three fixes inside, or one inside at walking or parking speed (under about 10 km/h), or a minute inside. The premises can include a strip along the street; a car going past at 40 km/h hasn't arrived.

## When there are no premises, or they look wrong

- `ok` false: use a circle round the pin (50-75 m) and mark the site for a look. `problem_code` says why: `no_premises` (often no building near the pin: see `problem` for how far the nearest is), `no_data`, `invalid` or `error`.
- Send these for a quick look before going live: `crosses_road` (premises hold part of a road: false arrivals from traffic), `store_may_be_unit` and `large_building` (one unit of a big building), `pin_moved` and `building_not_under_pin` (check it's the right building), `fallback`, `ml_footprint`, `large_centre`.
- Don't use confidence alone to decide: on the benchmark it barely orders sites by error. A missing flag isn't a clean bill either.
- `candidates: 3` gives other readings of an ambiguous site (another building, the whole centre) to choose from by hand.

Results are OpenStreetMap-derived: show their `attribution` wherever you show the polygons ([Data licence](../../README.md#data-licence)).
