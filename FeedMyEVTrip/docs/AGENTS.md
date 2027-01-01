# Agent instructions

Preferences for AI assistants working in this repository. Read this before making changes. When a preference is stated while working, add it under **Log** in the same session.

## Documentation

- Keep project notes in `FeedMyEVTrip/docs/` so they appear in the Xcode project navigator.
- `OVERVIEW.md` describes the product and how it works today. `ROADMAP.md` holds priorities, proposals, and open questions. Keep both current when behavior or plans change.
- Feature requirements and their future unit-test cases live in `FeedMyEVTrip/docs/requirements/`, one feature per file.
- That folder is excluded from the app target. New notes belong there, and the exclusion in `project.pbxproj` must still cover them.
- The repository-root `README.md` and `AGENTS.md` are links to their files in `FeedMyEVTrip/docs/`, so GitHub and coding agents find them at the root. The root `CLAUDE.md` imports `AGENTS.md` for Claude Code. Cursor reads the root `AGENTS.md` directly.

## Product

- The app finds restaurants the person likes along a drive that have a fast charger within walking distance.
- The first release is for personal road-trip testing.
- Charger discovery uses the bundled AFDC catalog. MapKit covers maps, places, routes, food, and navigation.
- Store the AFDC API key in the device Keychain. Never commit it.
- Leave payments, accounts, live charger status, and battery-range prediction alone unless they are explicitly requested. Current scope is in the [roadmap](ROADMAP.md).

## Code

- The app is SwiftUI and SwiftData. New app code belongs in the existing `App`, `Features`, `Models`, `Services`, and `Resources` folders.
- Default actor isolation is MainActor.
- Catalog fixture checks stay in `Tests/` and run with `swiftc` from the repository root, as described in the [README](README.md).

## Collaboration

- Change only what the current request needs.
- Create a git commit or push only when asked.
- When a change affects what a person sees or does in the app, verify it and say what could not be checked.

## Log

- 2027-01-01: Home and additional named destinations are editable, device-local shortcuts. Each search result has a three-dot menu to hide just that restaurant or charger location. Restore locations in Preferences.

- 2027-01-01: Each distinct restaurant gets its own vertical result. Remove horizontal restaurant browsing. More results appears at the bottom while checks remain and appends matches without moving existing rows.

- 2026-12-31: Offer Show other chargers on nearby results as well as route maps.

- 2026-12-24: Suggest places and contacts as either route field is edited. Keep the chosen postal address through swaps and use the custom start in driving directions.

- 2026-12-24: Default each new drive to My location, allow a different starting place, and let the person swap start and destination.

- 2026-12-23: Detours and arrivals for results and gray charger pins must follow the selected route shown on the map.

- 2026-12-23: Show driving route choices with the stop window highlighted on each before starting a food and charger search for the selected route.

- 2026-12-18: Sparse route searches should automatically continue after first results toward six distinct restaurant stops, within a bounded request budget, and show checked, pending, and exclusion counts without relaxing food, walking, or driving preferences.

- 2026-12-17: Route maps show only result chargers by default. A Show other chargers toggle reveals the gray non-result chargers; this replaces the always-visible pins in the 2026-12-09 entry.

- 2026-12-09: Route results never dead-end. Every charger in the stop window stays on the map (gray when not a result), Check more chargers continues the food check, opening a gray charger checks it on the fly, and the stop window, food preferences, and charging preferences can be changed in the results to search the same drive again.

- 2026-12-09: Place search shows two rows of Recents. Typing a name lists matching contacts that have an address. An Upcoming section lists calendar events in the next two weeks more than about 100 miles away, with their address, and is hidden when there are none. Recents are real chosen destinations, newest first. Each event's far/near answer is remembered until the event changes or the person moves about 50 miles; the 100-mile line is rough.

- 2026-12-08: Result map pins show each charger's number of matching restaurants within a walk instead of the result's list number, and result cards show the same count badge. Counts above 9 show 9+ so badges stay circles. This replaces the 2026-12-06 numbered-pin entry.

- 2026-12-08: A pin with one place to eat shows 1 like any other pin. The restaurant count never affects result order; a sort control for the results list (recommended, closest, most restaurants) is a later roadmap item.

- 2026-12-08: Include Rivian, FLO, and SWTCH alongside Tesla, ChargePoint, Electrify America, and EVgo when investigating charging-network app links.

- 2026-12-07: Include build-specific TestFlight release notes (What to Test) every time a build is requested. Update `docs/TestFlight/WhatToTest.en-US.txt` before committing; the root TestFlight link makes it available to Xcode Cloud.

- 2026-12-07: Also classify chargers as dealerships when their catalog/saved name contains a car manufacturer name (including aliases such as Chevy). Tesla and Rivian names alone are exempt because they operate standalone chargers; explicit dealership tags still apply.

- 2026-12-07: Charger details should open the actual Apple Maps charger listing, using a matched Place ID and Apple’s name when confident; ambiguous matches offer a Maps search. Availability is viewed in Apple Maps.

- 2026-12-06: Resolving the App Store Connect/TestFlight upload failure is the first to-do priority.

- 2026-12-06: Exclude dealership chargers is a persistent setting, on by default, for nearby and route searches.

- 2026-12-06: Tapping a result's charger row or result pin zooms straight to the charger and its food; no View details step in between (this replaces the 2026-10-03 View details flow for results).

- 2026-12-06: Driving detour is a setting (Preferences, search drawer, and stop window) with 3, 5, 10, and 15 minutes; the default is 5.

- 2026-12-06: Each result, in the list and for a selected charger, shows its places to eat as swipeable restaurant cards (next card peeking, “2 of 5 places to eat” with dots), each tappable for details, above the charger. The charger row opens the charger. Charger details must stay reachable right below the cards.

- 2026-12-06: Restaurant details open as a sheet closed with a top-right X, not a Done button; showing them inside the drawer was tried and rejected. Closing returns to where they were opened: the results list for a result card, the charger and its restaurant card for a pin.

- 2026-12-06: Tapping a restaurant on the map (a result pin, or a food pin after View details) previews it in the drawer as the same card the results list uses, with the charger info, instead of opening the full details sheet. Tapping the card opens full details.

- 2026-12-06: (Numbering replaced 2026-12-08 by restaurant counts.) Result cards and charger map pins are numbered in list order. A pin the person has opened turns a paler version of its color until the next search.

- 2026-12-06: A restaurant never leads two results. Chargers that share a lead restaurant are folded into one result, which says how many more chargers are within a walk.

- 2026-12-06: The report sheet's web app URL is built into the app from `FeedMyEVTrip/Resources/FoodReportEndpoint.txt`, which is git-ignored. Never commit that URL; the sheet link itself may be in the docs.

- 2026-12-06: The walking limit defaults to 5 minutes, and the choices are 5, 10, and 15 minutes; 20 minutes was removed.

- 2026-12-06: Apple Maps lookups are cached for one day in the Caches folder. Longer-lived memory (the 30-day charger food index) keeps only place IDs, food types and walking distances, never names or addresses, to stay within Apple's temporary-caching terms. Food lookups search every food category and filter locally.

- 2026-12-06: Restaurant details show their food types and how they were decided. Miscategorized places are reported to the person's own Google Sheet through an Apps Script web app whose URL is kept in the Keychain, never committed.

- 2026-12-06: Renamed `CODEX.md` to `AGENTS.md` so every coding agent finds it; Claude Code loads it through the root `CLAUDE.md`, and the Cursor rule that pointed here was removed.

- 2026-12-06: Food preferences have one Food types setting with six types (sit-down restaurants, fast casual, fast food, coffee & cafés, donuts & sweets, gas-station food). It replaces the Restaurants/Cafés/Bakeries toggles and the separate Chains setting. Hidden chains stay a separate list.

- 2026-12-06: Project docs are `OVERVIEW.md`, `ROADMAP.md`, `AGENTS.md`, and `requirements/`. The product brief and MVP status were merged into the overview and roadmap; AFDC notes moved into the station-catalog requirement. Keep docs in the repository, not in external docs.

- 2026-12-06: Nearby searches are food-first like route searches: only chargers with wanted food within a walk are shown, led by the restaurant. Junk food is filtered by name through chain groups (fast casual, fast food, coffee, donuts and snacks, gas-station food), each a preference, plus chains the person hides from a restaurant's details.

- 2026-11-07: The app finds restaurants the person likes that happen to have chargers, not chargers that happen to have restaurants. Route results are ranked by food match and lead with the restaurant.

- 2026-11-07: The target stop window defaults to hours and steps by 0.5 hours. Miles remain available. Preference rows in the search drawer edit their setting in place; rows for filters that don't exist yet are plain text.

- 2026-10-03: Style View details like the Apple Maps Website action: a rounded, lightly tinted button with a blue icon above its label.

- 2026-10-03: Closing charger details returns to the previous position in the results list and restores the results drawer height, as well as the map region.

- 2026-10-03: Charger selection uses a prominent View details button to zoom to the stop and show every matching nearby food option. Keep the top-left Results back button on initial charger selection. After View details, replace it with a top-right X that returns to the results list and restores the previous map region. Remove the Charging stop expand control and Back to area button.

- 2026-09-26: Started this file. Moved `AFDC_DATA.md` and `MVP_STATUS.md` into `docs/` so project notes live with the committed repository and stay out of the app bundle.
- 2026-09-26: Keep project notes in `FeedMyEVTrip/docs/` so they are visible in Xcode, and keep that folder out of the app target.
- 2026-09-26: Walking directions from a restaurant start at the selected charger and end at the restaurant.
- 2026-09-26: Charger connector preferences are CCS, NACS, and CHAdeMO. A stop stays in results when it has at least one selected connector.
- 2026-09-26: Detailed feature requirements and test cases live in `FeedMyEVTrip/docs/requirements/`, one feature per file.
- 2026-09-27: Keep product direction separate from concrete search-page behavior, which belongs in `docs/requirements/search/search-experience.md` and related feature requirement files. (Product direction now lives in `OVERVIEW.md` and `ROADMAP.md`.)
- 2026-12-23: Use the GitHub PR label `preview` to request an Xcode Cloud build through the existing “Preview Tag Added” workflow, which watches the exact Git tag `preview`.
