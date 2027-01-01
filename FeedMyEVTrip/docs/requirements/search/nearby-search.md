# Nearby search

Status: Implemented

Code: `FeedMyEVTrip/Features/Search/SearchView.swift`, `FeedMyEVTrip/Services/RouteStopService.swift` (`findNearby`), `FeedMyEVTrip/Services/AFDCChargerProvider.swift`

The map opens with no charger results. **Near a place** searches the local AFDC catalog inside the visible map region, applies connector preferences, and then checks food before showing anything. Like a route search, it finds places to eat that happen to have a charger within walking distance, not chargers that happen to have food.

## Requirements

### R1. Empty start

The Search tab opens on the map with no charger results loaded.

### R2. Region filter

A charger is inside the searched region when its latitude is within half the region’s latitude span of the center, and its longitude is within half the longitude span after normalizing the difference across the antimeridian.

### R3. Connector filter

After the region filter, only chargers allowed by [connector preferences](../chargers/connector-preferences.md) remain.

### R4. Empty results

When the region contains no catalog chargers, the message is “No chargers found near {place}.” When the region contains chargers and every one is removed by connector preferences, the message says none match the connector preferences.

### R5. Food first

By default, only chargers with food the person would want inside the walking limit are shown, using the [food types](../food/food-types.md) that are on. Saved chargers in the region are shown even without food. When nothing qualifies, the message names the walking limit and the place, and suggests a longer walk, different food preferences, or another area.

### R10. Show other chargers

Offer the toggle above the location button when compatible non-result chargers exist and no charger is selected. Each search starts with it off. Turning it on adds gray pins without changing the list or relaxing charger preferences. Tap a gray bolt for details or a question mark to check food. A match becomes a ranked result.

### R8. Food lookups

Before food lookups, the search looks for saved restaurant locations in the region and searches by name for up to 4 saved chains, newest first, with the region widened by one walk. Chargers within 150 m of each other share one food lookup. Each batch makes at most 16 food lookups to Apple Maps; spots in the one-day lookup cache don't count. Spots with a liked restaurant or a saved charger go first, then those closest to the center of the region, with the [charger food index](charger-food-index.md) skipping known dead spots and moving spots with only unwanted food last. The footer counts pending chargers and those without matching food. A completed lookup with no places clears the pending check. A failed request stays available for retry.

### R9. Results

Results are ordered by their best food match (saved place, then saved chain, then other food), then by distance from the center of the region. Each distinct restaurant gets its own vertical row with walking time, distance and charger. More results appears at the bottom while checks remain. Each tap checks up to 16 more uncached spots and appends new restaurants without moving existing rows. Each map pin shows how many matching places to eat are within a walk of its charger. Tapping a result opens that restaurant over the stop's details.

### R6. Search this area

Re-searching the visible map is available for nearby mode when no route results, charger, or in-progress search is showing. It replaces the current charger list with the new region’s matches.

### R7. Cancellation

Cancelling an in-progress nearby search leaves the previous results in place and does not show an error.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R2 | Unit | A region centered at latitude 40, longitude -74, with span 2 by 2 | A charger at 40.9, -74.9 is tested | It is inside the region |
| TC2 | R2 | Unit | The same region | A charger at 41.1, -74 is tested | It is outside the region |
| TC3 | R2 | Unit | A region centered at longitude 179 with a span that crosses 180 | A charger at longitude -179 inside that span is tested | It is inside the region |
| TC4 | R3 | Unit | NACS is off and CCS is on | A Tesla-only station is in the region | It is removed |
| TC5 | R4 | Unit | The region catalog is empty | Nearby search finishes | The message names the place and does not mention connector preferences |
| TC6 | R4 | Unit | The region has only NACS stations and NACS is off | Nearby search finishes | The message says no chargers match connector preferences |
| TC7 | R5 | Unit | Three chargers remain after connector filtering and only one has matching food within the walk | Nearby search finishes | Only that charger is shown |
| TC10 | R5 | Unit | A saved charger in the region has no matching food | Nearby search finishes | It is shown and marked as having no matching food |
| TC11 | R8 | Unit | Twenty charging spots are in the region and one has a saved chain within a walk | Food is checked | The saved-chain spot is checked first and 16 spots are checked in all |
| TC12 | R9 | Unit | Two stops have only preferred-type food, 3 km and 1 km from the center | Stops are ranked | The 1 km stop is first |
| TC8 | R6 | Integration | Nearby results are already showing | The map moves and Search this area is used | The list matches the new region and the old list is replaced |
| TC9 | R7 | Integration | A nearby search is running | The search is cancelled | No error is shown for the cancellation |
| TC13 | R10 | Integration | No food results, one compatible charger and one excluded charger | Toggle on and open the gray bolt | Only the compatible charger appears and its details open |
| TC14 | R10 | Integration | An unchecked charger has matching food | Open its gray pin, close details and toggle off | It stays as a result without a duplicate pin |
| TC15 | R10 | Integration | Other chargers are visible | Search a new area | Gray pins start hidden and the toggle appears only if needed |
| TC16 | R9 | Integration | Unchecked chargers remain | Tap More results at the bottom | The last visible row stays in place, new restaurants follow it, and the button disappears when checks finish |

## Later unit-test notes

Extract the region test from `AFDCChargerProvider.chargers(in:)` so TC1–TC3 do not need MapKit search. Connector cases can call `ChargerConnector.allows`.
