# Food details

Status: Implemented

Code: `FeedMyEVTrip/Features/Search/FoodDetailsView.swift`

Restaurant details open as a sheet titled with the restaurant name, closed with an X at the top right or by swiping down. In search, closing returns to where the details were opened: the results list for a result card, or the charger and its restaurant card for a pin or food row. The details show the walking estimate, address, food types, phone, and website when MapKit provides them, plus links to other apps. Saving a chain, a location, and a location note is specified in [saved restaurants](saved-restaurants.md).

## Requirements

### R1. Identity

The title is the place name, or “Food details” when the name is missing. The sheet shows the walking estimate from [nearby food](nearby-food.md) and a single-line address. A missing address shows “Address unavailable.”

### R2. Contact links

A phone number is shown only when one exists. The telephone link keeps digits and plus signs from that number. A website is shown only when one exists.

### R3. Apple Maps walking route

Open in Apple Maps requests walking directions whose first stop is the selected charger and whose destination is the restaurant.

### R4. Google Maps walking route

Open in Google Maps opens a directions URL with the charger coordinate as the origin, the restaurant coordinate as the destination, and travel mode walking.

### R5. Yelp

Search on Yelp opens a Yelp search for the restaurant name at the restaurant coordinate. It does not request directions.

### R6. Food types

Below the address, the sheet lists every [food type](food-types.md) the place belongs to, classified the same way search classifies it. A type that is off in Preferences is marked “(off)”, since a saved chain or location can still appear. A caption says how the types were decided: “Recognized by name,” “Apple Maps lists it as a café” (or bakery), or “Name not recognized, so it counts as sit-down.” Food saved with a stop keeps its Apple Maps category so its details classify the same way; food saved before this change has none and falls back to sit-down unless its name is recognized.

### R7. Report wrong food type

A Report wrong food type button below the food types opens the report sheet in [food-type reports](food-type-reports.md).

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | The place name is missing and no address is available | The sheet content is built | The title is “Food details” and the address is “Address unavailable” |
| TC2 | R2 | Unit | The phone number is “(609) 555-0142” | The telephone URL is built | The URL is `tel:6095550142` |
| TC3 | R2 | Unit | The phone number is “+1 609-555-0142” | The telephone URL is built | The URL keeps the leading plus |
| TC4 | R3 | Integration | A charger and a restaurant are selected | Open in Apple Maps is tapped | The Maps request is a walking route from that charger to that restaurant |
| TC5 | R4 | Unit | The charger is at 40.33, -74.79 and the restaurant is at 40.32, -74.78 | The Google Maps URL is built | The URL contains those coordinates as origin and destination and `travelmode=walking` |
| TC6 | R5 | Unit | The restaurant is named “The Front Porch” | The Yelp URL is built | The URL searches for that name at the restaurant coordinate and has no route origin |
| TC7 | R6 | Unit | “Dunkin’” labeled restaurant | Its details are built | The types are Coffee & cafés and Donuts & sweets, recognized by name |
| TC8 | R6 | Unit | “Blue Door Coffee” labeled café, Coffee & cafés off | Its details are built | The type is “Coffee & cafés (off)” and the caption names the Apple Maps café label |

## Later unit-test notes

TC2, TC3, TC5, and TC6 can be functions on the detail model. TC4 needs a Maps launch spy or a manual check.
