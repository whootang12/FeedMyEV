# Food-aware recommendations

Status: Implemented

Code: `FeedMyEVTrip/Services/RouteStopService.swift` (`find`, `StopFood`, `FoodTaste`), `FeedMyEVTrip/Features/Search/RouteStopCard.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`

The app looks for restaurants the person likes that happen to have a charger in walking distance. A route search checks food before it chooses which stops to check for driving time, and it shows each result led by its best restaurant.

## Requirements

### R1. Food before recommendation

A route stop is recommended only after its food within the walking limit is known. Chargers within 150 m of each other share one food lookup. A search makes at most 16 food lookups. Spots with a liked restaurant go first, then those closest to the route. The notice says how many spots were not checked.

### R2. Matching food required

A stop with no food inside the walking limit and selected categories is not recommended. The notice says how many chargers were left out for that reason. Saved chargers that fit the window and detour still appear, marked as having no matching food.

### R3. Liked restaurants

Before chargers are checked, the search finds the person's saved restaurant locations in the stop window. It also searches by name for up to 4 saved chains, newest first, along the stop-window part of the route, in at most 3 regions per chain. A charger within the walking limit of one of these places is a candidate even if it is up to one walk outside the 8 km corridor.

### R4. Order

Each stop's food is ordered saved places, then saved chains, then other food in the selected categories that isn't left out by [food exclusions](food-exclusions.md), nearest first within each group. The 10 stops with the best food get driving-time checks. Results are ordered by their best food match, then by increasing detour.

### R5. Restaurant-first results

A result shows its best restaurant first, with its match (saved place or saved chain) and walking time, then arrival and detour, other food at the stop, and the charger. Tapping a result opens that restaurant over the stop's details; closing it shows the charger and all of the stop's food without another lookup. Map pins for route results show the restaurant.

### R6. Failure

If a food lookup fails, its chargers are not recommended unless a liked restaurant is already known nearby, and the notice says food checks were incomplete. If Apple Maps limits requests, the search stops making food lookups and continues with what it has.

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

Do not add these as passing tests until a unit-test target exists.
