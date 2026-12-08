# Roadmap

Last updated: 2026-12-08

How the app works today is in the [overview](OVERVIEW.md).

The first priority is restoring App Store Connect uploads, followed by food-type accuracy, cuisine preferences and 150 kW+ charging.

**Top priorities**

1. **Fix App Store Connect uploads** — investigate why Xcode cannot upload to App Store Connect/TestFlight. The signed archive succeeds, but upload fails with “App Store Connect access for X36HA4FGA6 is required.” Check the Apple account sign-in and team access in Xcode, resolve the cause, and verify a successful TestFlight upload.
2. **Food-type accuracy** — use reports from Report wrong food type, collected in the [report sheet](https://docs.google.com/spreadsheets/d/13NKNhiEyEvelGsJREVcjPvY86XWqsDQJs4Fq6cuiyEM/edit), to fix the chain and keyword lists.
3. **Cuisine preferences** — choose cuisines you like or want to avoid (for example Thai and Mexican, no burgers), and have results match. This is the only "smarter food" work planned for now. Apple Maps has no cuisine label, so the likely approach is searching Apple Maps by cuisine name ("Thai restaurant") around each charging spot.
4. **Fast-charging filter** — show only chargers that can charge at 150 kW or more, and optionally filter by network. The AFDC catalog lists connectors per station, not per stall, so power needs checking.

**Later**

- Real walking routes instead of straight-line estimates
- A journey-first search that replaces choosing "Along a route" or "Near a place"
- Tags on saved chargers
- Unit tests from the test cases in the requirement docs
- Road-trip validation on familiar routes: charger coverage, detour accuracy, walking access, throttling and cancellation
- Type-ahead suggestions for the route starting place
- The restaurant catalog below
- Uploads with an App Store Connect API key, so TestFlight builds don't depend on Xcode's sign-in

**Out of scope for now**

- Ratings and price, which would need a second data source such as Yelp or Google
- Live charger availability inside Feed My EV (charger details now link to Apple Maps to view availability where provided)
- Battery level and range prediction
- Multi-stop trips and CarPlay
- Accounts, payments, StoreKit and iCloud sync
- Visit history ("Been here") and advanced saved-stop sorting and filtering

## Restaurant-count map pins (planned)

Planned 2026-12-08, not started. Result pins will show how many matching restaurants are within a walk of that charger instead of the result's list number. A pin reading 4 means four places to eat that you'd want, so you can see the best-fed spots at a glance.

**Behavior**

- The count is the charger's own matching food: places within the walking limit that pass food types, hidden chains and saved places (`RouteStop.food.count`). It equals the total in that charger's carousel (“1 of 4 places to eat”).
- Chargers folded into one result (same lead restaurant) each show their own count, not a shared number.
- The color and states stay the same: yellow for saved food, orange for other food, paler once opened until the next search, larger when selected.
- A result with no matching food (a saved charger kept without food) shows the bookmark charger pin instead of “0”.
- Counts of 1 to 99 are shown exactly; larger counts show “99+”. Two-digit counts widen the circle into a capsule.
- Hiding a chain from restaurant details lowers the counts on the map right away.
- VoiceOver reads “Taco Spot, 4 places to eat within a walk, near Electrify America, viewed”.
- List cards drop the result number and show the same count badge as their lead charger's pin, so a card and its pin still look alike. (See open questions.)

**Implementation** (line numbers are approximate)

1. `Features/Search/RouteStopCard.swift`: rename `ResultNumberBadge` to `RestaurantCountBadge(count:color:isSeen:size:)`. Show `99+` above 99 and use a capsule with a minimum width of `size` so two digits fit. Keep `color(for:isSavedCharger:)`.
2. `RouteStopCard`: replace `number: Int?` with the badge driven by `stop.food.count`, shown only when the stop has food.
3. `Features/Search/SearchView.swift` `mapView` (about line 176): drop `let numbers = resultNumbers`. For a charger with a `routeStop` whose food isn't empty, draw `RestaurantCountBadge(count: stop.food.count, …)`. Remove the `fork.knife` branch, which numbering made unreachable. A result stop without food gets the bookmark/bolt pin but still calls `previewResult`; a charger with no stop keeps `select`.
4. Delete `resultNumbers` (about line 947) and remove `number: index + 1` from the results list (about line 433). Use `ForEach(RouteStop.onePerRestaurant(currentStops))` without `enumerated()`.
5. Update the docs: the Food-first results row in `OVERVIEW.md`; R20 and TC24 in `requirements/search/search-experience.md` (“numbered pin” → count pin); “Map pins show the restaurant” in `requirements/search/nearby-search.md`; and mark the 2026-12-06 numbering entry in `AGENTS.md` as replaced.
6. Add test cases to `search-experience.md`:
   - A pin's count equals its carousel total.
   - Two folded chargers with 3 and 5 places show 3 and 5.
   - Hiding a chain present at a charger lowers that pin's count by one.
   - A saved charger kept without food shows the bookmark pin and opens its result.
   - 120 matching places show “99+”.

**Verify:** build for the simulator and run a nearby search in a dense area (more than 9 places) and on a highway route. Check that the pins are readable in light and dark mode, that paler seen pins still read, that capsules don't crowd overlapping pins more than circles did, and that the VoiceOver labels are right. Overlap in dense areas can only be judged on a device.

**Open questions**

- [ ] With numbers gone, should list cards show the count badge (recommended) or no badge at all?
- [ ] Should a pin with only one place to eat look different, for example smaller, to push people toward spots with choice?
- [ ] Should results be sorted by count anywhere, or should count stay display-only while the best match still drives order?

## Apple Maps charger listings (done)

Implemented 2026-12-07: search and saved-charger details resolve an Apple EV-charger listing on demand, use its name when confidently matched, and link to its place card. Unmatched or ambiguous chargers offer a Maps search. Place IDs persist; Apple names stay in memory for up to one day. The user-verified Red E listing in Sharon is associated with AFDC station 422960. Simulator capture verified the live Sharon Place ID lookup and the charger-details action. Device validation of automatic discovery, offline fallback and the Maps availability display remains to be done.

## Dealership filter (done)

Preferences now has **Exclude dealership chargers**, on by default for nearby and route searches, including saved chargers identified in the catalog. Uses AFDC's `CAR_DEALER` facility type plus manufacturer names in catalog/saved charger names. Whole-word matching includes aliases such as Chevy and VW; Tesla and Rivian names alone are exempt. This heuristic can hide non-dealer locations named for brands (for example Lincoln), and dealers without a known brand or AFDC tag may still appear. The bundled catalog retains facility types, and older device snapshots are supplemented by bundled metadata.

## Charger food cache (done)

Implemented 2026-12-06: a one-day lookup cache in the Caches folder, food lookups that cover every food category so changing types needs no lookup, and a 30-day [charger food index](requirements/search/charger-food-index.md) of place IDs, food types and walking distances that skips dead spots and spends lookups on unknown spots. The index only helps places already searched, so the restaurant catalog is still needed for first searches. Once both exist, catalog counts give the first guess and the index corrects them from fresher Apple Maps results.

**Not done:** looking places up again by Apple place ID (`MKMapItemRequest`). One food lookup refreshes every place near a charger in one request, which is cheaper than one request per place.

## Restaurant catalog (proposed)

A bundled catalog of restaurants near every DC-fast charger would make search instant and remove the 16-spot limit. It would be built from open map data, not Apple Maps.

**Why not cache Apple Maps results:** Apple's developer agreement lets apps cache Apple Maps data only temporarily, to improve performance, and the cache must be deleted after use. A lasting restaurant database built from Apple Maps searches would break those terms. The app now keeps full lookups for one day and only place IDs and food types for 30 days.

**How it would work:**

1. Offline, build the catalog the same way the charger catalog is built: for each DC-fast station in the AFDC data, keep every food place within a 15-minute walk (about 1.2 km).
2. Store each place's name, location, food type and cuisine. Open data labels these directly: OpenStreetMap separates restaurant, fast food and café and tags cuisine (pizza, thai, burger); Overture Maps has categories such as pizza restaurant.
3. Bundle it with the app and refresh it every 30 days with the charger catalog.
4. Search reads the catalog: no Apple Maps lookups, no rate limits, and every charger checked.
5. Apple Maps is still used when you open a restaurant, for current hours, phone and directions.

**What it unlocks:** cuisine preferences without name lists, food types from real labels instead of chain names, and checking every charger along a route.

**Candidate sources:** [Overture Maps places](https://docs.overturemaps.org/guides/places/) (broad coverage, permissive license), [OpenStreetMap](https://www.openstreetmap.org/copyright) (good cuisine tags; attribution and share-alike rules apply), Foursquare Open Source Places. Coverage and licenses need checking before choosing.

**Size:** not yet measured. It depends on the number of DC-fast stations and how many places fall within a walk of each.

## Open questions

- [ ] Cuisine: pick from a fixed list of cuisines, or type any cuisine?
- [ ] Sit-down is the catch-all, so a local counter-service place with an unknown name lands there. Is that acceptable?
- [ ] Should anyone besides you get the app through TestFlight?
- [ ] Should the restaurant catalog come before cuisine preferences, since cuisine depends on it?
- [ ] Which open data source has the best restaurant coverage near rural highway chargers?
