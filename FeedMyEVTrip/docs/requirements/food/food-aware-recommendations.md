# Food-aware recommendations

Status: Implemented

Code: `FeedMyEVTrip/Services/RouteStopService.swift` (`find`, `StopFood`, `FoodTaste`), `FeedMyEVTrip/Features/Search/RouteStopCard.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`

The app looks for restaurants the person likes that happen to have a charger in walking distance. A route search checks food before it chooses which stops to check for driving time, and it shows each result led by its best restaurant.

## Requirements

### R1. Food before recommendation

A route stop is recommended only after its food within the walking limit is known. Chargers within 150 m of each other share one food lookup. A batch makes at most 16 fresh food lookups. Sparse route searches can automatically run two more batches after showing initial results. Spots with a liked restaurant go first, then those closest to the route. On a route, the unchecked chargers stay on the map and can be checked later; see [route search](../search/route-search.md) R8a.

### R2. Matching food required

A stop with no food inside the walking limit in the selected food types is not recommended. The notice says how many chargers were left out for that reason. Saved chargers that fit the window and detour still appear, marked as having no matching food.

### R3. Liked restaurants

Before chargers are checked, the search finds the person's saved restaurant locations in the stop window. It also searches by name for up to 4 saved chains, newest first, along the stop-window part of the route, in at most 3 regions per chain. A charger within the walking limit of one of these places is a candidate even if it is up to one walk outside the 8 km corridor.

### R4. Order

Each stop's food is ordered saved places, then saved chains, then other food in the selected [food types](food-types.md), nearest first within each group. The 10 stops with the best food get driving-time checks. Results are ordered by their best food match, then by increasing detour.

### R5. Restaurant-first results

A result shows its number and arrival and detour (or distance), then every place to eat at the stop as swipeable cards, best match first, then the charger. Each restaurant card shows the name, match (saved place or saved chain) and walk, and food types; the next card peeks in from the edge, and a “1 of 6 places to eat” line with dots shows the position. Tapping a restaurant card opens that restaurant's details over the stop's details; closing them returns to the results list. Tapping the charger row shows the charger with the same carousel (see [search experience](../search/search-experience.md) R20). A map pin does the same as the charger row. Map pins are covered in R8.

### R6. Failure

If a food lookup fails, its chargers are not recommended unless a liked restaurant is already known nearby, and the notice says food checks were incomplete. If Apple Maps limits requests, the search stops making food lookups and continues with what it has.

### R7. Each restaurant once

The results list never shows the same restaurant as the lead of two results. Results keep their order; a result whose best restaurant already leads an earlier result is folded into it, and that result says how many more chargers are within a walk of the restaurant. Two results are the same restaurant when they have the same Apple Maps place ID, or, when either has none, the same name (ignoring case) within 50 m. Results without food, such as saved chargers, are never folded. Map pins still show every charger.

### R8. Numbered pins

Results are numbered from 1 in list order, and each result card shows its number. Every charger in the results has a map pin showing its result's number; a charger folded into another result shares that result's number. The pin's color shows the match: yellow for a saved place or chain, orange for other food, purple for a saved charger without food, green otherwise. The selected charger's pin is larger. Opening a charger, from its pin or its card, marks its pin as seen, drawn in a paler version of the same color. Seen marks last until the next search.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R2 | Unit | Two chargers pass the detour limit and only one has food inside the walking limit | Recommendations are built | Only the charger with food is returned |
| TC2 | R2 | Unit | Every detour-qualified charger has no food in range | Recommendations are built | The list is empty and the notice says food removed the stops |
| TC3 | R4 | Unit | Two stops have only preferred-type food, with detours of 20 and 8 minutes | Stops are ranked | The 8-minute detour is first |
| TC4 | R4 | Unit | A stop with a saved chain has a 15-minute detour and a stop with other food has a 3-minute detour | Stops are ranked | The saved-chain stop is first |
| TC5 | R4 | Unit | A stop has a saved place 600 m away and a café 50 m away | Its food is ordered | The saved place is first |
| TC6 | R1 | Unit | Three chargers are 50 m apart and one is 2 km away | Chargers are grouped | There are two groups |
| TC7 | R6 | Unit | The food check fails for one candidate and succeeds with a match for another | Recommendations are built | Only the successful match is recommended, and the notice says the food check was incomplete |
| TC8 | R7 | Unit | Three stops in order: A and B both lead with Outpost Pizza, C leads with Norwalk | The list is built | Two results: A with 1 more charger, then C |
| TC9 | R7 | Unit | Two stops lead with “Subway” 2 km apart, neither with a place ID | The list is built | Both are listed |
| TC10 | R8 | Unit | Results A (with folded charger A2), B, and C | Numbers are assigned | A and A2 are 1, B is 2, C is 3 |
| TC11 | R8 | Integration | Result 2's pin is tapped, then a new search runs | The map is shown after each | Pin 2 is pale after the tap, and no pin is pale after the new search |

Do not add these as passing tests until a unit-test target exists.
