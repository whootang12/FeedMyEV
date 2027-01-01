# Type-ahead search

Status: Partial

Code: `FeedMyEVTrip/Services/LocationSearchCompleter.swift`, `FeedMyEVTrip/Services/PersonalPlacesService.swift`, `FeedMyEVTrip/Features/Search/SearchView.swift`, origin field in `FeedMyEVTrip/Features/Search/FindMyStopView.swift`

The destination field in the search drawer shows MapKit suggestions as the person types, and choosing one keeps the resolved place for the search. Both route fields show matching contacts and MapKit suggestions from two characters onward. The main search drawer still requests suggestions for any non-empty text.

Place search also reads the phone's contacts and calendar, with permission. Contacts whose name matches the typed text and that have a postal address are listed above the MapKit suggestions. With an empty field, an **Upcoming** section lists calendar events in the next two weeks whose location is more than about 100 miles from the current location; the section is hidden when there are none. Recents are the destinations actually chosen in place search, most recent first, two rows per page; the section is hidden until there is one. Contacts and events are read each time place search opens. Whether each event is far away is remembered in the Caches folder (only the event’s location text, its last change date, the far/near answer, and where the person was), so an event is looked up again only when it changes or the person is more than about 50 miles from where it was decided.

## Requirements

### R1. Suggestions while typing

After the user pauses typing in a place field, the app shows place suggestions for the current text.

### R2. Choosing a suggestion

Choosing a suggestion fills that field with the selected place and uses that place for the next search.

### R3. Short input

Fewer than two characters does not request suggestions.

### R4. Stale responses

A slower response for an older query does not replace suggestions for the current query.

### R5. Contacts while typing

Typing part of a contact's name (full name, nickname or company) lists that contact's addresses, one row per address, above place suggestions. Contacts without a postal address are not listed.

### R6. Upcoming trips

With an empty field, calendar events starting in the next 14 days whose location resolves to more than 100 miles from the current location are listed under Upcoming, soonest first, with date and address. Online-meeting locations are ignored. Without events like that, or without calendar or location access, the Upcoming section is not shown.

### R7. Upcoming lookups are remembered

An event's far/near answer is reused without an Apple Maps lookup while the event's location and last change are unchanged and the current location is within about 50 miles of where the answer was decided. A failed lookup is not remembered.

### R8. Recents

Choosing a destination in place search records it at the front of Recents, removing an older copy, keeping at most 16. Choosing a recent looks its text up again. Recents is hidden when empty.

### R9. Common destinations

With an empty query, Home opens setup until an address is saved. Search a contact by name, select a place or enter an address and confirm it. iOS does not expose the identity of My Card to this app. The plus button adds named destinations. Store confirmed shortcuts locally and allow editing or removal. Use the saved coordinates directly. Recents retain the visited address without a shortcut label that could become stale.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R3 | Unit | The field contains one character | The suggestion delay elapses | No lookup is requested |
| TC2 | R1 | Integration | The field contains “Penning” | The suggestion delay elapses | Suggestions for that text are shown |
| TC3 | R2 | Integration | A suggestion is visible | The user chooses it | The field shows that place, and search uses it |
| TC4 | R4 | Unit | A request for “Pen” is still running when the query becomes “Pennington” | The “Pen” response arrives last | The visible suggestions belong to “Pennington” |
| TC5 | R5 | Integration | A contact “Alex Tester” has a home address | The user types “Ale” | “Alex Tester” with that address is listed first; choosing it searches that address |
| TC6 | R6 | Integration | An event in 5 days is 300 miles away and another is 10 miles away | Place search opens | Upcoming lists only the far event |
| TC7 | R6 | Integration | No event in the next 14 days is over 100 miles away | Place search opens | No Upcoming section is shown |
| TC8 | R7 | Unit | An event's answer was decided 10 miles from here and the event hasn't changed | Place search opens | No lookup is made for it |
| TC9 | R7 | Unit | The event's location was edited, or the person is now 200 miles away | Place search opens | It is looked up again |
| TC10 | R8 | Unit | Recents are A, B | The person chooses B | Recents are B, A |

Test Home with and without Contacts permission, picking one of two addresses, cancelling an edit, relaunching, changing Home, adding Work, and removing both. Verify that old Home addresses cannot be selected under the Home label from Recents.

Apply TC1–TC5 to both route fields. Test a contact with two addresses. Choose the second, swap, edit the other field and verify the chosen address remains visible and supplies the start coordinate for routes and Apple Maps driving directions to a charger.
