# Route search

Status: Implemented

Code: `FeedMyEVTrip/Services/RouteStopService.swift`, `FeedMyEVTrip/Features/Search/FindMyStopView.swift`, `FeedMyEVTrip/Features/Search/StopWindowEditor.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`

**Along a route** finds public DC-fast chargers in a stop window, checks driving time, and orders the stops that stay within the detour limit.

## Requirements

### Route choice before search

Request alternate driving routes from MapKit. Show each route’s name, duration, miles and map with the estimated window in orange. Use the same fraction of route length in previews and results, clipping the end at the destination. Time windows assume uniform speed for display. Actual arrival checks still use driving directions.

Test multiple routes with different durations and distances in both units. Verify no charger or food lookup starts until confirmation, Back returns to editing, a single valid route is preselected, and a drive ending at or before the lower bound is disabled. Select the second route and verify results and repeat searches retain its geometry and detour baseline.

### R1. Stop window

A stop window has a unit of minutes or miles and an inclusive lower and upper bound. `StopWindow.contains` uses minutes when the unit is minutes, and miles when the unit is miles.

### R2. Window before the destination

If the direct driving time or distance to the destination is not greater than the window’s lower bound, the search fails with a message that the destination is before the stop window.

### R3. Starting place

Each new drive starts at My location. Type a different start or clear it to restore My location. Swap exchanges both endpoints, including a selected place’s exact map item and My location. When My location is the destination, clearing the start requires a new starting place. Only drives using My location require a device location. Both fields offer contact and place suggestions. Resolve contacts by postal address and show the selected address under the name. Apple Maps driving directions to a route charger use the resolved custom start. Nearby directions and drives starting at My location use the current position.

Test a return trip to My location, two swaps with a selected place, editing a swapped place, two typed places without location access, and opening a new drive after overriding its start.

An origin or destination that cannot be resolved fails with a message naming which place failed.

### R4. Route geometry

Distance is measured along the route polyline. A requested distance is clamped to the polyline. Positions between vertices are linearly interpolated in map points. A coordinate’s projection is the closest point on any segment, reported as distance along the route and perpendicular offset. A polyline with fewer than two points has length 0 and a projection offset of infinity.

### R5. Corridor

Unsaved candidates must fall inside the route’s bounding rectangle expanded by 8 km, within 8 km of the polyline, and inside the stop window expanded by 12% for minutes or 2% for miles. They are ordered by perpendicular offset. Each batch checks food at up to 16 uncached charging spots, then driving time for up to 10 unsaved candidates with matching food, prioritized by food match and then route offset.

### R6. Saved candidates

Saved chargers skip the corridor filter and the initial 10-candidate driving cap. Each is replaced by the matching catalog station when one exists, then kept only when [connector preferences](../chargers/connector-preferences.md) allow it. Matching uses AFDC station ID, then Apple place ID, then a distance of 20 meters or less.

### R7. Detour

Compare driving via the charger with uninterrupted driving between the same two points on the selected route. Round the closest point along the route to the nearest 8 km and use points 12 km either side, clipped to the trip. Reuse the selected route for a whole-trip comparison. Otherwise choose the closest local alternative by maximum separation across 25 ordered samples. If none stays within 250 m, leave the check incomplete. Reuse each matched baseline within a batch. Subtract its time from the two local legs and clamp at zero.

Estimate arrival from the selected route’s proportional time and distance before the first point plus the actual driving approach to the charger. Apply this calculation to initial, continued and gray-pin checks. A stop is kept only when that value is at most the Driving detour setting. Its choices are 3, 5, 10, and 15 minutes, and the default is 5. It can be changed in Preferences, in the search drawer's Charging needs, and in the route's stop window. A stored value that is no longer a choice, such as the former 20, 30, or 45 minutes, becomes 15 at launch; the earlier 10 is kept. Detours do not include charging or meal time.

### R8. Order and notice

Accepted stops are ordered by food match, then increasing detour. Partial failures add an incomplete-results notice. Throttling during candidate checks preserves completed results and pauses automatic continuation. Coverage reports candidate chargers checked and qualifying, food checks pending, driving checks pending, no matching food, outside the stop window, and over the detour limit separately. These counts describe candidates found by the approximate corridor, not every charger on the entire drive; multiple qualifying chargers can share one restaurant card.

### R8a. Unchecked chargers stay available

A route result keeps every charger in the stop window that isn't a result, with why: food not checked, driving time not checked, no matching food, outside the window, or over the detour limit. The notice gives these counts instead of a count of unchecked spots.

The map shows only result chargers by default, including when there are no results. A **Show other chargers** toggle above the location button reveals or hides the other chargers in gray without changing the results list or running a search. It is available in the route overview when there are other chargers, stays set while opening a charger and returning, and resets off for a new route search or Search this drive again. One with matching food shows its restaurant count; one without shows a charger symbol, or a question mark when it hasn't been checked. Chargers that were checked and turned down are paler.

While any charger hasn't been checked, the results list offers **More results** with how many remain. It runs the same food check (at most 16 Apple Maps lookups) on the unchecked chargers, then driving checks for the 10 best new food stops, and adds those that fit. Each manual or automatic batch appends new restaurants at the bottom. Existing rows keep their order and the feed keeps its scroll position.

Opening a gray charger zooms to it and shows its food, looking it up if needed. If its food or driving time hadn't been checked, it is checked then; a charger with food that fits the window and detour becomes a result. Otherwise the drawer says why it isn't one, such as the detour it would add.

### R8a.1. Automatic continuation for sparse results

First results appear without waiting for additional batches. If fewer than six distinct restaurant-led stops are present, unchecked candidates remain, and the first batch completed without failures or throttling, automatically run up to two more batches. Saved chargers without food do not count toward the target. Chargers sharing a lead restaurant count once.

Publish each completed batch while preserving the current map and selection. Stop automatic checking at six distinct food stops, after two additional batches, when no candidates remain, when a batch makes no progress in either food checks or completed candidate checks, or after incomplete/throttled requests. The target is checked between batches, so a batch may produce more than six results. Each batch allows up to 16 fresh food lookups and 10 driving checks (up to two local legs and one shared baseline request per candidate). Initial saved-charger checks and saved-chain searches are separate. More results remains available after automatic checking finishes. Starting another search cancels the old work, including checks queued behind automatic continuation, and prevents stale updates. A throttle during saved-chain lookup also prevents fresh food and driving requests for the remainder of that batch. All preferences remain unchanged.

### R8b. Change the window or preferences from results

The results' Target Stop Window card edits the stop window and driving detour in place and offers **Search this drive again**. The results' restaurant and charging tabs offer the same button below their preferences. It reuses the route already found and applies the stop window, detour, walking limit, food preferences, and charger preferences as they are now, then shows the results tab. With no results, the card opens expanded and the message points to these actions instead of only suggesting changes.

### R9. Map display

The route shows a start marker, a destination marker, and a highlighted segment for the requested window. The highlighted segment is an approximation. Acceptance uses the calculated driving estimates.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | A window of 60–120 minutes | Arrival is 60, 120, and 121 minutes | 60 and 120 are inside; 121 is outside |
| TC2 | R1 | Unit | A window of 30–50 miles | Arrival is 40 miles and 90 minutes | The miles value decides, so 40 miles is inside |
| TC3 | R2 | Unit | Direct travel is 40 minutes and the window starts at 60 | The route is validated | The search fails because the destination is before the window |
| TC4 | R4 | Unit | A two-point polyline | A distance before the start, at the midpoint, and past the end is requested | Results are the start, the interpolated midpoint, and the end |
| TC5 | R4 | Unit | A polyline with one point | Its length and a projection are requested | Length is 0 and the projection offset is infinite |
| TC6 | R4 | Unit | A straight segment with a repeated vertex | A nearby coordinate is projected | Along-route distance and offset match the closest segment, and the zero-length vertex does not break the fraction |
| TC7 | R5 | Unit | Candidates at 7.9 km and 8.1 km from the polyline, inside the window | The corridor filter runs | Only the 7.9 km candidate remains, and it is ordered before farther candidates |
| TC8 | R5 | Unit | 13 unsaved candidates with food pass the corridor | Driving checks are selected | Only the 10 highest-priority candidates with food are checked in the first batch |
| TC9 | R6 | Unit | A saved stop matches a catalog station by AFDC ID, and that station is NACS-only while NACS is off | Candidates are prepared | The saved stop is excluded |
| TC10 | R6 | Unit | A saved stop has no catalog match and no connector codes | Candidates are prepared | The saved stop remains and is not subject to the initial 10-candidate driving cap |
| TC11 | R6 | Unit | Two chargers have different IDs and coordinates 19 meters apart, then 21 meters apart | `ChargerResult.matches` is evaluated | 19 meters matches; 21 meters does not, unless an AFDC or place ID matches |
| TC12 | R7 | Unit | The selected section takes 10 minutes and the two local legs take 7 and 5 minutes | Detour is calculated | Detour is 2 minutes |
| TC13 | R7 | Unit | The two legs sum to less than the direct trip | Detour is calculated | Detour is 0 |
| TC14 | R7 | Unit | Maximum detour is 15 minutes | A stop’s detour is 15 and another is 16 | Only the 15-minute stop is kept |
| TC15 | R8 | Unit | Accepted detours are 12, 4, and 9 minutes | Results are returned | For equal food matches, order is 4, 9, 12 |
| TC16 | R8 | Integration | One driving request is throttled | Route search runs | Completed candidate results are retained, a throttling notice appears, and automatic checking pauses |
| TC17 | R9 | Integration | A route search succeeds | The map is shown | Start, destination, and the window highlight are visible, and listed stops match the calculated window |
| TC18 | R7 | Unit | No detour is stored | The setting is read | It is 5 minutes |
| TC19 | R7 | Unit | The stored detour is 30 | The app launches | It is 15 |
| TC20 | R8a | Integration | 55 spots in the window, 16 looked up, none with food | Route search finishes | No initial results; gray pins stay hidden; automatic continuation checks more candidates, then More results shows any remainder and the window card is expanded |
| TC21 | R8a | Integration | Results with unchecked chargers | More results is tapped | Up to 16 more spots are looked up, fitting food stops are added, and the unchecked count drops |
| TC22 | R8a | Integration | An unchecked gray charger with food that fits | It is opened | Its food is shown, its driving time is checked, and its pin becomes a restaurant-count pin |
| TC23 | R8a | Integration | A gray charger with food that adds 12 minutes when the limit is 5 | It is opened | The drawer says it adds about 12 minutes, over the 5-minute limit, and it stays gray |
| TC24 | R8b | Integration | Route results | The window is widened and Search this drive again is tapped | The route isn't recalculated and results use the new window |
| TC25 | R8b | Integration | Route results | Fast food is turned on in the restaurant tab and Search this drive again is tapped there | The results tab opens, the route isn't recalculated, and fast food can appear in results |
| TC26 | R8b | Integration | Route results | CHAdeMO-only is set in the charging tab and the drive is searched again | Only chargers with CHAdeMO appear, as results or gray pins |
| TC27 | R8a | UI | Route results with other chargers | Toggle Show other chargers on and off | Only results initially; gray pins appear when on and disappear when off; results list and camera remain unchanged |
| TC28 | R8a | UI | Show other chargers enabled | Open a gray charger, return, then search the drive again | Toggle remains on after returning; new search resets it off |
| TC29 | R8a.1 | Unit | Two distinct food stops and pending candidates | Continuation is evaluated | Continue unless paused or two additional batches have run |
| TC30 | R8a.1 | Unit | Ten chargers but only two lead restaurants | Continuation is evaluated | Restaurant count, not charger count, controls the target |
| TC31 | R8a.1 | Unit | No pending candidates, no progress, six distinct stops, or request failure | Continuation is evaluated | Stop automatic checking |
| TC32 | R8 | Unit | Mixed result and exclusion statuses | Coverage is rendered | Counts sum to all candidate chargers; window and detour failures are separate |
| TC33 | R8a.1 | Integration | Sparse initial results | Additional batch completes | Initial cards remain usable and new results appear without resetting the map |
| TC34 | R8a.1 | Integration | Automatic batch running | A new route search starts | Old work is cancelled and cannot replace new results |
| TC35 | R8a.1 | Integration | Boston to Pennington, NJ | Search using device preferences | Record coverage after each batch and confirm the target/budget/stop reason; do not assume six qualifying stops exist |

| TC36 | R8a.1 | Unit | Food checks finish but driving remains pending | Total pending count stays the same | Continue within the batch budget because food checking made progress |
| TC37 | R8a.1 | Integration | A gray-charger check is queued behind automatic checking | A new search starts | Cancellation reaches the active batch and every queued check; no old results replace the new search |
| TC38 | R8 | Integration | Saved-chain lookup is throttled | Initial search continues | Cached food can be processed, but no fresh food or driving requests run in that batch |

## Later unit-test notes

`StopWindow`, `RouteGeometry`, detour math, candidate capping, and `ChargerResult.matches` can be tested without a live route. TC16 and TC17 need MapKit.

Standalone coverage and continuation-policy checks: `swiftc FeedMyEVTrip/Services/RouteSearchCoverage.swift Tests/RouteSearchCoverageChecks.swift -o /tmp/route-search-coverage-checks && /tmp/route-search-coverage-checks`. Live MapKit throttling, progressive UI updates, and Boston–Pennington still require device/simulator validation.

### Validation — 2026-12-21

Debug iOS Simulator build and standalone coverage checks passed. On the iPhone 17 simulator, Boston–Pennington with a 1.5–2.5-hour window, five-minute walk and detour limits, and all food types showed four results while an automatic driving batch continued. After an incomplete request the app retained those four results, paused automatic checking, and offered More results. Coverage was 21 of 67 candidates checked: four qualifying, 12 outside the window, five over detour, 30 food-pending, and 16 driving-pending. Other chargers stayed hidden by default. This run validates progressive display and pause behavior, not a guarantee of six stops. Live throttling and cancelling a gray-charger check queued behind automatic work still need targeted verification.

Regression check for R7 — choose an alternate route and offer a faster parallel road for the local baseline. Only the matching section may be used. If the matching section is unavailable, report an incomplete check. Verify that an unrelated 35-minute difference elsewhere on the trip leaves the local detour unchanged.
