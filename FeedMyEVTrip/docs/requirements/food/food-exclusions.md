# Food exclusions

Status: Implemented

Code: `FeedMyEVTrip/Models/FoodExclusions.swift`, `FeedMyEVTrip/Services/RouteStopService.swift` (`FoodTaste.match`), `FeedMyEVTrip/Features/Settings/FoodPreferencesView.swift`, `FeedMyEVTrip/Features/Settings/HiddenChainsView.swift`, `FeedMyEVTrip/Features/Search/FoodDetailsView.swift`

Apple Maps labels food only as restaurant, café, or bakery. It has no fast-food or cuisine labels. To keep junk out of results, places are recognized by business name and left out if the person doesn't want them.

## Requirements

### R1. Chain groups

Preferences lists five groups: Fast casual, Fast food, Coffee chains, Donuts, sweets & snacks, and Gas-station food. Each can be included or left out. Only Fast casual is included by default. The same toggles appear under Chains in the search drawer's restaurant preferences.

### R2. Name matching

A place belongs to a group when its normalized name equals one of the group's chain names or starts with it followed by a space. Some short names, such as "Subway" and "Sonic", must match exactly. The donut group also matches words such as "donut", "doughnut", "ice cream", and "frozen yogurt" anywhere in the name. The gas-station group matches words such as "travel center" and "truck stop". Normalizing lowercases the name, removes accents, apostrophes, and periods, turns "&" into "and", and turns other punctuation into spaces.

### R3. Hidden chains

From a restaurant's details, Hide this chain stores its name. Places with that normalized name are left out of all results. Hiding a chain removes it from saved chains, and saving a chain removes it from hidden chains. Preferences → Hidden chains lists them, and swiping one away shows it again. Results on screen drop the hidden chain right away, and a stop with no food left is removed unless its charger is saved.

### R4. Precedence

A saved location is always included. Otherwise a hidden chain is left out. A saved chain is included even when its group is left out. Any other place in a left-out group is left out.

### R5. Where it applies

Exclusions apply to route results, nearby results, and the food list for a selected charger. A charger whose only nearby food is excluded counts as having no matching food.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | No group settings are stored | Exclusions are read | Every group except Fast casual is left out |
| TC2 | R2 | Unit | Fast food is left out | "McDonald’s", "Chick-fil-A", and "In-N-Out Burger" are checked | Each is excluded |
| TC3 | R2 | Unit | The donut group is left out | "Sal's Donut Shop" is checked | It is excluded |
| TC4 | R2 | Unit | Every group is left out | "Subway Diner", "Sonic Sushi Bar", and "Olive Garden" are checked | None is excluded |
| TC5 | R3 | Unit | "Dunkin'" is hidden | "DUNKIN" is checked, then "dunkin’" is hidden again | It is hidden, and the list still has one entry |
| TC6 | R4 | Unit | Coffee chains are left out and Starbucks is a saved chain | A Starbucks is matched | It is a saved-chain match |
| TC7 | R4 | Unit | A chain is hidden and one of its locations is saved | That location is matched | It is a saved-place match |
| TC8 | R3 | Integration | Nearby results show a stop whose only food is a chain | That chain is hidden from its details | The stop leaves the results without a new search |
