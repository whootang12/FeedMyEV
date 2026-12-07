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
