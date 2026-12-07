# Roadmap

Last updated: 2026-12-06

How the app works today is in the [overview](OVERVIEW.md).

The next two priorities are cuisine preferences and 150 kW+ charging. The third is open.

**Top priorities**

1. ## Charger food cache\*\* - More aggressive caching strategy to improve result quaity and performance
2. Cuisine preferences** — choose cuisines you like or want to avoid (for example Thai and Mexican, no burgers), and have results match. This is the only "smarter food" work planned for now. Apple Maps has no cuisine label, so the likely approach is searching Apple Maps by cuisine name ("Thai restaurant") around each charging spot.
3. **Fast-charging filter** — show only chargers that can charge at 150 kW or more, and optionally filter by network. The AFDC catalog lists connectors per station, not per stall, so power needs checking.

**Later**

- Real walking routes instead of straight-line estimates
- A journey-first search that replaces choosing "Along a route" or "Near a place"
- Tags on saved chargers
- Unit tests from the test cases in the requirement docs
- Road-trip validation on familiar routes: charger coverage, detour accuracy, walking access, throttling and cancellation
- Type-ahead suggestions for the route starting place
- The charger food cache and restaurant catalog below
- Uploads with an App Store Connect API key, so TestFlight builds don't depend on Xcode's sign-in

**Out of scope for now**

- Ratings and price, which would need a second data source such as Yelp or Google
- Live charger availability
- Battery level and range prediction
- Multi-stop trips and CarPlay
- Accounts, payments, StoreKit and iCloud sync
- Visit history ("Been here") and advanced saved-stop sorting and filtering

## Charger food cache (proposed)

Remember what each charger's food lookup found, so later searches skip dead spots and spend their 16 lookups where they matter. This works on its own and before any catalog exists.

**What to store**, per charger, keyed by AFDC station ID, on the device only:

- when it was checked, and the walking limit used
- counts by food type, for example 3 sit-down, 1 fast casual, 2 fast food, 1 coffee
- the Apple Maps place IDs (`MKMapItem.Identifier`) found, which Apple allows apps to keep and look up again later
- whether it was a dead spot, with no food at all within the walk

**How search uses it:**

1. Skip chargers checked recently that had no food.
2. Rank chargers whose counts fit the current food types first. Turning off fast food demotes a charger with only fast food, with no new lookup.
3. Spend lookups on chargers that are unknown or stale.
4. Treat an entry as stale after 30 days, or when the walking limit is raised above the one it was checked with.

**Limits:** Apple allows caching Map Data only temporarily, to improve performance. Counts kept on the device with an expiry fit that; a lasting database shared between users does not. The cache only helps places already searched, so the restaurant catalog is still needed for first searches. Once both exist, catalog counts give the first guess and the cache corrects them from fresher Apple Maps results.

## Restaurant catalog (proposed)

A bundled catalog of restaurants near every DC-fast charger would make search instant and remove the 16-spot limit. It would be built from open map data, not Apple Maps.

**Why not cache Apple Maps results:** Apple's developer agreement lets apps cache Apple Maps data only temporarily, to improve performance, and the cache must be deleted after use. A lasting restaurant database built from Apple Maps searches would break those terms. The app's current 7-day cache is already flagged for review against them.

**How it would work:**

1. Offline, build the catalog the same way the charger catalog is built: for each DC-fast station in the AFDC data, keep every food place within a 20-minute walk (about 1.6 km).
2. Store each place's name, location, food type and cuisine. Open data labels these directly: OpenStreetMap separates restaurant, fast food and café and tags cuisine (pizza, thai, burger); Overture Maps has categories such as pizza restaurant.
3. Bundle it with the app and refresh it every 30 days with the charger catalog.
4. Search reads the catalog: no Apple Maps lookups, no rate limits, and every charger checked.
5. Apple Maps is still used when you open a restaurant, for current hours, phone and directions.

**What it unlocks:** cuisine preferences without name lists, food types from real labels instead of chain names, and checking every charger along a route.

**Candidate sources:** [Overture Maps places](https://docs.overturemaps.org/guides/places/) (broad coverage, permissive license), [OpenStreetMap](https://www.openstreetmap.org/copyright) (good cuisine tags; attribution and share-alike rules apply), Foursquare Open Source Places. Coverage and licenses need checking before choosing.

**Size:** not yet measured. It depends on the number of DC-fast stations and how many places fall within a walk of each.

## Open questions

- [ ] What should the third priority be?
- [ ] Cuisine: pick from a fixed list of cuisines, or type any cuisine?
- [ ] Sit-down is the catch-all, so a local counter-service place with an unknown name lands there. Is that acceptable?
- [ ] Should anyone besides you get the app through TestFlight?
- [ ] Should the charger food cache come first, since it needs no new data source?
- [ ] Should the restaurant catalog come before cuisine preferences, since cuisine depends on it?
- [ ] Which open data source has the best restaurant coverage near rural highway chargers?
