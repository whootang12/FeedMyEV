# Food preferences

Status: Implemented

Code: `FeedMyEVTrip/Models/FoodPreferenceKeys.swift`, `FeedMyEVTrip/Features/Settings/FoodPreferencesView.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`

Preferences stores how far the person will walk. Which food to include is in [Food types](food-types.md).

## Requirements

### R1. Walking time

The maximum walk choices are 5, 10, and 15 minutes. The default is 5. The value persists across launches. A stored value that is no longer a choice, such as the former 20 minutes, becomes 15 at launch.

### R2. Estimate disclosure

The walking section says the times are straight-line estimates.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | No walking value is stored | The preference is read | The maximum is 5 minutes |
| TC2 | R1 | Unit | The stored value is 10 | The preference is read | The maximum is 10 minutes |
| TC3 | R1 | Integration | The person selects 15 minutes and leaves Preferences | Food is searched for a selected charger | The search radius uses 15 minutes |
| TC4 | R1 | Unit | The stored value is 20 | The app launches | The stored value is 15 |

Radius conversion is specified in [Nearby food](nearby-food.md).
