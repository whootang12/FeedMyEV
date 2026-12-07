# Food types

Status: Implemented

Code: `FeedMyEVTrip/Models/FoodTypes.swift`, `FeedMyEVTrip/Services/RouteStopService.swift` (`FoodTaste`), `FeedMyEVTrip/Features/Settings/FoodPreferencesView.swift`, `FeedMyEVTrip/Features/Search/SearchExperienceComponents.swift` (`RestaurantPreferencesCard`), `FeedMyEVTrip/Features/Settings/HiddenChainsView.swift`, `FeedMyEVTrip/Features/Search/FoodDetailsView.swift`

The person chooses which of six food types to include. Apple Maps labels food only as restaurant, café, or bakery, with no fast-food or cuisine label, so most types are recognized by business name. Chains can also be hidden one at a time.

## Requirements

### R1. Types

The types are Sit-down restaurants, Fast casual, Fast food, Coffee & cafés, Donuts & sweets, and Gas-station food. Each can be on or off. Sit-down and Fast casual are on by default. The last type that is on can't be turned off. Preferences lists the types with examples; the search drawer's restaurant preferences has the same toggles under Food types.

### R2. Classifying a place

A place belongs to every type whose chain names or keywords match its name. A chain name matches when the normalized place name equals it or starts with it followed by a space; some short names, such as "Subway" and "Sonic", must match exactly. Donuts & sweets also matches words such as "donut", "ice cream", and "frozen yogurt" anywhere in the name; Gas-station food matches words such as "travel center" and "truck stop". A place whose name matches no type is Coffee & cafés when Apple Maps labels it a café, Donuts & sweets when labeled a bakery, and Sit-down otherwise. Normalizing lowercases the name, removes accents, apostrophes, and periods, turns "&" into "and", and turns other punctuation into spaces.

### R3. Hidden chains

From a restaurant's details, Hide this chain stores its name. Places with that normalized name are left out of all results. Hiding a chain removes it from saved chains, and saving a chain removes it from hidden chains. Preferences → Hidden chains lists them, and swiping one away shows it again. Results on screen drop the hidden chain right away, and a stop with no food left is removed unless its charger is saved.

### R4. Precedence

A saved location is always included. Otherwise a hidden chain is left out. A saved chain is included even when its type is off. Any other place is left out when any of its types is off.

### R5. Search categories

Food lookups always search Apple Maps restaurants, cafés, and bakeries together. Places whose types are off are removed afterward, so changing types needs no new lookup.

### R6. Where it applies

Food types apply to route results, nearby results, and the food list for a selected charger. A charger whose only nearby food is left out counts as having no matching food.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | No type settings are stored | Exclusions are read | Every type except Sit-down and Fast casual is off |
| TC2 | R2 | Unit | — | "McDonald’s", "Chick-fil-A", "In-N-Out Burger", "Subway", and "Cook Out" are classified | Each is Fast food |
| TC3 | R2 | Unit | — | "Sal's Donut Shop" is classified | It is Donuts & sweets |
| TC4 | R2 | Unit | — | "Subway Diner", "Sonic Sushi Bar", and "Olive Garden", labeled restaurants, are classified | Each is Sit-down |
| TC5 | R2 | Unit | — | "Dunkin’" is classified | It is Coffee & cafés and Donuts & sweets |
| TC6 | R2 | Unit | — | "Blue Door Coffee" labeled café and "Main St Bakery" labeled bakery are classified | They are Coffee & cafés and Donuts & sweets |
| TC7 | R3 | Unit | "Dunkin'" is hidden | "DUNKIN" is checked, then "dunkin’" is hidden again | It is hidden, and the list still has one entry |
| TC8 | R4 | Unit | Coffee & cafés is off and Starbucks is a saved chain | A Starbucks is matched | It is a saved-chain match |
| TC9 | R4 | Unit | A chain is hidden and one of its locations is saved | That location is matched | It is a saved-place match |
| TC10 | R4 | Unit | Coffee & cafés is on and Donuts & sweets is off | A Dunkin’ is matched | It is left out |
| TC11 | R5 | Unit | Coffee & cafés is off | A food lookup is made | It searches restaurants, cafés, and bakeries, and cafés are removed from the results |
| TC12 | R3 | Integration | Nearby results show a stop whose only food is a chain | That chain is hidden from its details | The stop leaves the results without a new search |
