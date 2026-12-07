# Charger food index

Status: Implemented

Code: `FeedMyEVTrip/Services/ChargerFoodIndex.swift`, `FeedMyEVTrip/Services/RouteStopService.swift` (`checkFood`)

The app remembers what each charger's food lookup found, so later searches skip dead spots and spend their Apple Maps lookups where they matter. It works with any search, before a restaurant catalog exists.

## Apple's terms

Apple's developer agreement lets apps cache Apple Maps data only temporarily, to improve performance. The index therefore keeps no names, addresses, phone numbers, or websites. It keeps only Apple Maps place IDs, the food types this app assigned, and walking distances, for 30 days, on the device. Apple designs place IDs to be stored and looked up later, but its agreement doesn't explicitly exempt them, so this is a judgment call to revisit if Apple's terms change. Full place details always come from a fresh lookup or the one-day [lookup cache](place-lookup.md).

## Requirements

### R1. What is stored

Each entry is keyed by AFDC station ID and holds when it was checked, the walking limit used, and one record per food place within that walk: its Apple Maps place ID when available, its food types, and its walking distance in whole meters. A charger without an AFDC station ID is not indexed. The index is a JSON file in Application Support.

### R2. When it is written

Every food lookup that reaches Apple Maps for a charger, from a route search, a nearby search, a saved charger, or a selected charger, replaces that charger's entry. A charger that shares a lookup with nearby chargers gets its own entry, limited to its own walk.

### R3. Lifetime

Entries older than 30 days are dropped when the index loads and when it is written.

### R4. Outlook

For the current search, a charger is:

- **Unknown** when it has no entry, the entry is 30 days old or more, or the current walking limit is more than 1 m longer than the one checked.
- **Dead spot** when no stored place is within the current walk.
- **Unwanted** when every place within the walk has a food type that is off.
- **Promising** otherwise.

Hidden chains aren't considered, since names aren't stored.

### R5. How search uses it

Chargers within 150 m share a lookup spot. Spots with a liked restaurant or a saved charger go first. Then spots with any promising or unknown charger, by offset; then spots whose chargers are all unwanted or dead spots; spots whose chargers are all dead spots are skipped without a lookup and count as checked with no food. At most 16 lookups go to Apple Maps per search. Spots already in the one-day lookup cache don't count toward that limit. After a throttled lookup, only cached spots are still checked.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R4 | Unit | No entry for a station | Its outlook is read | It is unknown |
| TC2 | R4 | Unit | An entry checked 30 days and 1 second ago | Its outlook is read | It is unknown |
| TC3 | R4 | Unit | An entry checked with a 1,200 m walk | The outlook is read for 1,600 m, then 800 m | Unknown, then based on places within 800 m |
| TC4 | R4 | Unit | An entry with no places | Its outlook is read | It is a dead spot |
| TC5 | R4 | Unit | An entry with two fast-food places and Fast food off | Its outlook is read | It is unwanted |
| TC6 | R4 | Unit | An entry with one fast-food place and one sit-down place and Fast food off | Its outlook is read | It is promising with a count of 1 |
| TC7 | R2 | Unit | A charger has an AFDC station ID and two places within the walk and one beyond | A lookup is recorded | The entry has two places with types and rounded distances, and no names |
| TC8 | R5 | Integration | Twenty spots, five of them known dead spots | Route search runs | The five are skipped and up to 16 of the rest are looked up |
| TC9 | R5 | Integration | Ten spots already in the lookup cache and twelve unknown | Nearby search runs | All ten cached spots and 16 unknown spots are checked |

## Later unit-test notes

TC1–TC7 can use `ChargerFoodIndex.outlook(of:walkingMeters:excluding:now:)` and an index initialized with a temporary file URL.
