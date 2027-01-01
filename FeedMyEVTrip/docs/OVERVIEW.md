# Overview

Last updated: 2026-12-08

Feed My EV Trip finds places you'd want to eat that have a fast charger within walking distance — not chargers that happen to have food. It is a personal road-trip app, tested through TestFlight.


What comes next is in the [roadmap](ROADMAP.md). Testable behavior for each feature is in [feature requirements](requirements/README.md).

## Product

Feed My EV Trip treats a stop as one decision: where it falls on the drive, the charger, the food, the walk, and the detour. The goal is a few good stops, not the longest list of chargers. Food leads; the charger is how you get there.

The first release is a personal road-trip tool. It assumes the person is parked or a passenger; a driver-safe or CarPlay experience is a separate concern.

**Principles**

- Begin with the journey, not a search mode.
- Ask for the minimum needed to make progress.
- Let people say what they want in familiar terms: miles, driving time, meal time, place, cuisine, chain.
- Make assumptions visible and editable, and say why a stop is recommended.
- Use the map for context and checking, not as the first step.

## How search works

Every search is food-first: a charger only shows up if there is food you'd want within your walking limit.

There are two ways to search:

- **Along a route** — each new drive starts at My location. Both fields suggest contacts and places as you type. Swapping keeps the selected addresses. Directions to a route charger use the custom start when set. You pick a stop window (for example 1.5–3 hours or 80–150 miles into the drive) and the longest detour you'll accept. **Show routes** previews each Apple Maps route with its estimated stop window in orange. Pick a route, then tap **Search for food and chargers**.
- **Near a place** — a destination you picked, your current location, or "Search here" on the map.

Both follow the same steps:

1. Find DC-fast chargers in the area that have one of your connectors, hiding explicitly Tesla-only sites by default and excluding AFDC-tagged dealerships and stations with manufacturer names by default (except Tesla and Rivian names alone).
2. Look for your saved restaurant locations and saved chains nearby.
3. Check food within your walking limit of each charging spot, leaving out food types you turned off and chains you hid. Up to 16 spots are looked up in Apple Maps per batch to bound request volume. Spots looked up in the last day don't count, and spots the app remembers as having no food within the walk are skipped.
4. Drop chargers with no food you'd want. Saved chargers stay, marked as having no matching food.
5. Route search only: check the 10 best food stops. Compare local drives with and without the charger between points on the selected route. Arrival combines the estimated time along the selected route before the approach with driving directions to the charger.
6. Rank results: saved places, then saved chains, then other food. Ties go to the smaller detour, or the stop nearer the center of a nearby search.

Nearby and route maps show only result chargers by default. In nearby searches, **Show other chargers** reveals compatible chargers without matching food and those still unchecked. Tap an unchecked pin to check for food. **Show other chargers**, above the location button, toggles the other chargers in the stop window in gray: ones not checked yet, ones without food you'd want, and ones outside the window or detour limit. Both feeds list each restaurant once vertically, with walking and charger details. **More results** checks the next batch when work remains and appends new matches without changing your position. Route searches also check driving times. After showing the first results, sparse route searches automatically run up to two more batches toward six distinct restaurant-led stops. Each completed batch appears immediately; automatic checking stops on incomplete requests, throttling, no progress, or exhausted candidates. Manual checking remains available. Coverage counts separate pending food and driving checks, no matching food, outside-window arrivals, and excessive detours. Opening a gray charger checks it on the spot and makes it a result if it fits. The stop window, food preferences, and charging preferences can be changed from the results and the same drive searched again without re-entering it.

Each result leads with its best restaurant and the walk to it, then arrival time or distance, detour, other food there, and the charger.

Charger details also offer network actions for Tesla, ChargePoint, Electrify America, EVgo, Rivian, FLO, and SWTCH. Tesla, ChargePoint, and SWTCH attempt an app handoff with a website fallback; the other four currently open their websites. A copy action transfers the charger name and address. Access notes are shown, and unknown access is never presented as confirmed compatibility. **Preferences → Vehicle access** controls hiding known Tesla-only sites on the next search.

## Core features

| Area | What it does today |
| --- | --- |
| Food-first results | Route and nearby searches show only chargers with food you'd want, led by the restaurant. Each charger's map pin shows how many places to eat you'd want are within a walk, and each result card shows the same count; pins you've opened turn paler. |
| Food preferences | Walking limit of 5 (default), 10 or 15 minutes (straight-line estimate). Food types to include. Hidden chains. |
| Driving detour | The most extra driving a route stop may add: 3, 5 (default), 10 or 15 minutes. In Preferences and the search drawer. |
| Saved restaurants | Save a whole chain or one location, with a note per location. Saved ones rank first and are never filtered out. |
| Chargers | Bundled federal AFDC catalog of U.S. public DC-fast stations, refreshed every 30 days. Filter by CCS, NACS and CHAdeMO. Exclude dealership chargers is on by default in Preferences; it uses AFDC tags plus whole-word car-brand names, except Tesla and Rivian names alone. |
| Route search | Stop window in hours or miles, a detour limit, and real driving times for the top candidates. |
| Apple Maps charger listings | Opening charger details looks for a confident Apple EV-charger match. Matched chargers use Apple’s name for the session and open its actual place card; unmatched chargers offer a Maps search. Availability is viewed in Apple Maps where provided. |
| Saved chargers | List and map with notes. Considered when they fit the trip or area and charger preferences. |
| Restaurant details | Address, phone, website, walking directions in Apple Maps, Google Maps and Yelp links. Save or hide the chain. |
| Common destinations | Set Home from a contact address or place search. Use + to add named places and the shortcut menu to edit or remove them. Shortcuts stay on the device. |
| Hidden locations | The three-dot menu on each result hides a restaurant location or charger from nearby and route searches. Restore it under Preferences → Hidden Locations. |
| Destination search | Suggestions as you type a destination, with matching contacts that have an address listed first. Before typing, Recents lists destinations you chose before, newest first, and an Upcoming section lists calendar events in the next two weeks more than about 100 miles away, when there are any. |

## Food types

Preferences has one Food types setting with six types. Hidden chains are a separate list.

Apple Maps only labels food as restaurant, café or bakery, with no fast-food or cuisine label. So types are recognized by business name: a built-in list of chains plus a few words such as "donut" or "travel center". A place with an unrecognized name is Coffee & cafés if Apple Maps calls it a café, Donuts & sweets if a bakery, and Sit-down otherwise. A place in several types (Dunkin' is coffee and donuts) can be shown if at least one category is checked.

| Food type | What's in it | Examples | On by default |
| --- | --- | --- | --- |
| Sit-down restaurants | Any restaurant not recognized as another type, including local places and sit-down chains | Local diners, Thai, Olive Garden | Yes |
| Fast casual | Order-at-the-counter chains with fresher food | Chipotle, Sweetgreen, Panera, Cava | Yes |
| Fast food | Drive-through and national delivery chains | McDonald's, Taco Bell, KFC, Domino's | No |
| Coffee & cafés | Coffee chains and anything Apple Maps labels a café | Starbucks, Dunkin', Peet's | No |
| Donuts & sweets | Donut shops, bakeries, ice cream, pretzels, smoothies | Krispy Kreme, Cinnabon, local donut shops | No |
| Gas-station food | Convenience and travel-center food | Wawa, Sheetz, Buc-ee's | No |

**Where pizza goes:**

- National delivery and carry-out chains (Domino's, Pizza Hut, Papa John's, Little Caesars) are **Fast food**.
- Build-your-own pizza chains (MOD Pizza, Blaze, &pizza, Pieology) are **Fast casual**.
- Independent pizzerias and sit-down pizza chains (for example California Pizza Kitchen) are **Sit-down**.

A saved location always shows, and a saved chain shows even if its food type is off. A hidden chain never shows. Hide a chain from a restaurant's details; un-hide it in Preferences.

A restaurant's details list its food types and how they were decided: by name, by Apple Maps' café or bakery label, or as sit-down because the name wasn't recognized. Report wrong food type sends the place, the suggested types and a reason to a Google Sheet you set up in Preferences → Food Type Reports.

## Current limitations

- Chargers are filtered by connector, not verified charging power.
- Walking times are straight-line estimates, not pedestrian routes.
- Route discovery uses an approximate corridor around the route and checks driving time for a limited number of candidates, so failed requests can leave results incomplete.
- Detours exclude charging and meal time. The stop-window highlight on the map is approximate.
- Saved charger food names are a snapshot from when the charger was saved.
- A saved chain matches only the exact place name (ignoring case): a saved "Wawa" does not match "Wawa #12".
- Apple place lookups are cached on the device for one day. For 30 days the app also remembers, per charger, only Apple place IDs, food types and walking distances, without names or addresses. Apple doesn't explicitly allow storing place IDs, so that is a judgment call.
- Real road-trip validation is still outstanding. The app builds and the route-math checks pass, but search coverage and on-road use are untested.
