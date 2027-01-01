# Roadmap

Last updated: 2026-12-21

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
- The restaurant catalog below
- Uploads with an App Store Connect API key, so TestFlight builds don't depend on Xcode's sign-in
- A sort control for the results list: recommended (today's order, by best food match), closest (distance or detour), most restaurants, and possibly others. Pins keep their counts whatever the sort.

**Out of scope for now**

- Ratings and price, which would need a second data source such as Yelp or Google
- Live charger availability inside Feed My EV (charger details now link to Apple Maps to view availability where provided)
- Battery level and range prediction
- Multi-stop trips and CarPlay
- Accounts, payments, StoreKit and iCloud sync
- Visit history ("Been here") and advanced saved-stop sorting and filtering

## Sparse route results (implemented; road-trip validation pending)

Route searches now show initial results and automatically check up to two additional batches toward six distinct restaurant-led stops. Counts show pending checks and separate food, window, and detour exclusions. Throttling preserves completed results and pauses automatic checking. A Boston–Pennington simulator run on 2026-12-21 verified initial results remain visible during automatic checks and survive an incomplete request; the run retained four results and offered manual continuation. Validate with actual iPhone preferences and cache, including throttling and queued-check cancellation; six results are a target, not a guarantee.

Next coverage improvements to evaluate: distribute candidates across the stop window, improve time-window sampling, and retry negative food findings sooner. These are not part of the automatic-continuation change.

## Results-only route map (done)

Implemented 2027-01-01: editable Home and common destinations, plus location-specific hiding and restoration for restaurants and chargers.

Implemented 2027-01-01: nearby and route feeds show one row per restaurant. **More results** appends matches below existing rows.

Implemented 2026-12-31: nearby searches also offer [Show other chargers](requirements/search/nearby-search.md).

Implemented 2026-12-17: route maps start with only result chargers. **Show other chargers** reveals the gray pins when wanted; checking more chargers and opening gray pins remain available. See [R8a of route search](requirements/search/route-search.md).

## Restaurant-count map pins (done)

Implemented 2026-12-08: result pins show how many matching places to eat are within a walk of each charger instead of the result's list number, and result cards show the same count badge. Behavior and test cases are in [R21 of the search experience](requirements/search/search-experience.md). Counts above 9 show 9+ so every pin stays a circle. A pin with one place to eat shows 1, styled like any other. The count is display-only and does not change result order; a person-chosen sort is listed under Later.

## Charging-network links and Tesla access

Implemented 2026-12-08: **Hide Tesla-only chargers** defaults on for nearby and route searches. Explicit AFDC access sentences distinguish Tesla-only, NACS partner, and all-vehicle sites; unknown or contradictory notes remain unconfirmed and visible. The refreshed starter catalog includes access notes and network IDs. Saved-charger details use catalog metadata by AFDC ID.

Charger details retain Apple Maps and add network actions for Tesla, ChargePoint, Electrify America, EVgo, Rivian, FLO, and SWTCH, plus copying the charger name/address. Tesla tries its app scheme; ChargePoint and SWTCH try registered universal links, with website fallback. Rivian, FLO, Electrify America, and EVgo currently offer explicitly labeled website actions. No station-specific app route is promised.

Remaining: verify installed-app handoffs and missing-app fallbacks on iPhone; establish supported app routes for the four website-only networks and station-specific routes where available. Link registration is evidence of association, not proof of the destination screen. Details and test cases are in [station catalog](requirements/chargers/station-catalog.md).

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
