# Food preferences

Status: Implemented

Code: `FeedMyEVTrip/Models/FoodPreferenceKeys.swift`, `FeedMyEVTrip/Features/Settings/FoodPreferencesView.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`

Preferences stores how far the person will walk. Which food to include is in [Food types](food-types.md).

## Requirements

### R1. Walking time

The maximum walk choices are 5, 10, 15, and 20 minutes. The default is 15. The value persists across launches.

### R2. Estimate disclosure

The walking section says the times are straight-line estimates.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | No walking value is stored | The preference is read | The maximum is 15 minutes |
| TC2 | R1 | Unit | The stored value is 10 | The preference is read | The maximum is 10 minutes |
| TC3 | R1 | Integration | The person selects 20 minutes and leaves Preferences | Food is searched for a selected charger | The search radius uses 20 minutes |

Radius conversion is specified in [Nearby food](nearby-food.md).
