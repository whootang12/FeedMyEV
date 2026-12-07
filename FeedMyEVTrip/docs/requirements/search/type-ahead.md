# Type-ahead search

Status: Partial

Code: `FeedMyEVTrip/Services/LocationSearchCompleter.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`, origin field in `FeedMyEVTrip/Features/Search/FindMyStopView.swift`

The destination field in the search drawer shows MapKit suggestions as the person types, and choosing one keeps the resolved place for the search. The route starting-place field has no suggestions yet. Any non-empty text requests suggestions, so R3 is not met.

## Requirements

### R1. Suggestions while typing

After the user pauses typing in a place field, the app shows place suggestions for the current text.

### R2. Choosing a suggestion

Choosing a suggestion fills that field with the selected place and uses that place for the next search.

### R3. Short input

Fewer than two characters does not request suggestions.

### R4. Stale responses

A slower response for an older query does not replace suggestions for the current query.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R3 | Unit | The field contains one character | The suggestion delay elapses | No lookup is requested |
| TC2 | R1 | Integration | The field contains “Penning” | The suggestion delay elapses | Suggestions for that text are shown |
| TC3 | R2 | Integration | A suggestion is visible | The user chooses it | The field shows that place, and search uses it |
| TC4 | R4 | Unit | A request for “Pen” is still running when the query becomes “Pennington” | The “Pen” response arrives last | The visible suggestions belong to “Pennington” |

TC2–TC4 apply to the destination field now. Do not add TC1, or the starting-place cases, as passing tests until that behavior exists.
