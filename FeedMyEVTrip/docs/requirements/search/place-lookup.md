# Place lookup and cache

Status: Implemented

Code: `FeedMyEVTrip/Services/MapSearchService.swift`

MapKit resolves destination text and nearby food. Apple's developer agreement allows Map Data to be cached only temporarily, to improve performance, so successful lookups are kept for one day in the Caches folder, which the system can also clear. Charger discovery does not use this cache. What each charger's food lookup found is summarized separately, without place details, in the [charger food index](charger-food-index.md).

## Requirements

### R1. Destination resolution

A destination query is looked up as natural language. The first returned place is the resolved place. An empty result resolves to no place.

### R2. Destination cache

The cache key is `destination:` plus the query in lowercase. A fresh cached place is returned without a new MapKit request.

### R3. Food cache key

A food search key includes latitude and longitude to four decimal places and the radius rounded to whole meters. Every food search covers restaurants, cafés, and bakeries in one request, whatever food types are on; types that are off are filtered afterward. Changing food types therefore never misses the cache.

### R4. Cache lifetime and size

Entries older than one day are dropped on load, on read, and on write. At most 150 entries are kept, newest first. All services share one cache file. The earlier seven-day cache in UserDefaults is deleted on first load.

### R5. Empty results are not cached

A lookup or food search that returns no places does not replace or create a cache entry.

### R6. Throttling

A throttled MapKit request is retried up to two more times, with delays of about 0.75 seconds, then 1.5 seconds, plus a small random amount. A third throttle fails as throttled. Cancellation is not retried.

### R7. Other failures

A URL error is reported as network unavailable. Any other MapKit failure is reported as service unavailable.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R2 | Unit | A cached destination exists for “Pennington” | “pennington” is resolved | The cached place is returned and no new request is required |
| TC2 | R3 | Unit | A search at 40.12344, -74.98765 with radius 1200.4 | The cache key is built | The key is `food:40.1234:-74.9877:1200` |
| TC3 | R4 | Unit | An entry created 1 day and 1 second ago | The cache loads | The entry is absent |
| TC4 | R4 | Unit | 150 fresh entries | Another entry is stored | 150 entries remain and the oldest is gone |
| TC10 | R3 | Unit | A food search was cached with Coffee & cafés off | Coffee & cafés is turned on and the same spot is searched | The cached places are returned without a new request |
| TC5 | R5 | Unit | A query returns no places | The result is stored | The cache has no entry for that key |
| TC6 | R6 | Unit | The first two attempts are throttled and the third succeeds | The search runs | The third response is returned |
| TC7 | R6 | Unit | Three attempts are throttled | The search runs | The error is throttled |
| TC8 | R6 | Unit | A search is cancelled during a throttle delay | Cancellation is requested | The error is cancellation, not throttle |
| TC9 | R7 | Unit | The request fails with a URL error, then with another MapKit error | Each error is mapped | The results are network unavailable, then service unavailable |

## Later unit-test notes

Cache key, expiry, and size need the cache file location injected. Retry tests need a stub in place of `MKLocalSearch`.
