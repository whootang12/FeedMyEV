# Station catalog

Status: Implemented

Code: `FeedMyEVTrip/Models/AFDCStation.swift`, `FeedMyEVTrip/Services/AFDCChargerProvider.swift`, `Tests/AFDCCatalogChecks.swift`

Charger discovery uses a local U.S. public DC-fast catalog from AFDC. The bundled snapshot works without a network request. Refresh is separate and documented in [Charger data](charger-data.md).

## Requirements

### R1. Eligible station

A station is eligible only when all of these hold: country is US, fuel type is ELEC, access is public, status is E, DC-fast port count is greater than 0, and latitude and longitude are finite and inside -90...90 and -180...180.

### R2. Complete download

Decoding a catalog requires `total_results` greater than 0 and equal to the fuel-station array length. After eligibility and duplicate-ID removal, at least one station must remain. Otherwise the download is incomplete and must not replace a working snapshot.

### R3. Duplicate IDs

When two eligible records share an ID, the first is kept.

### R4. Connector labels

AFDC codes shown to the user are J1772COMBO as CCS, TESLA as NACS, CHADEMO as CHAdeMO, and J1772 as J1772 AC. Any other code is shown unchanged.

### R5. Summary

The station summary joins the network name, the DC-fast port count, and the connector labels with “ · ”, skipping empty parts.

### R6. Which snapshot loads

The app loads the newer of the bundled snapshot and a previously downloaded snapshot, compared by download date. An empty or wrong-version snapshot is ignored.

### R7. Stale catalog

The catalog is stale 30 days after its download date. A missing date is stale. Automatic refresh is attempted only when a search needs chargers, and at most once an hour while an older catalog is still available. A failed automatic refresh keeps the old stations and sets a warning.

### R8. Dealership preference

Preferences → Charger locations has **Exclude dealership chargers**, on by default for new and existing installs without an explicit value. It persists across launches and applies to the next nearby or route search. Exclude `facility_type = CAR_DEALER` before food lookups and ranking, including saved chargers matched to catalog metadata. Turning it off restores those chargers subject to the other filters. Saved records are not deleted. Also infer dealership status from whole-word manufacturer names in the original catalog/saved station name, including aliases such as Chevy and VW. Match case-insensitively and normalize punctuation/underscores to spaces. Tesla and Rivian names alone do not infer a dealership; an explicit CAR_DEALER flag or another manufacturer in the same name still does. Unknown facility types remain eligible only when the name does not match. This derived classification does not overwrite catalog metadata, and the existing toggle controls both sources. Use the original name, not a subsequently resolved Apple Maps display name.

Keep facility types in bundled and downloaded snapshots. Older snapshots without the field must decode, with missing types filled from the bundled catalog by AFDC ID. Catalog eligibility/counts do not change with the preference.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | A public available US DC-fast station with valid coordinates | Eligibility is evaluated | The station is eligible |
| TC2 | R1 | Unit | Copies of that station with status P, latitude 999, country CA, zero DC-fast ports, or a non-finite longitude | Eligibility is evaluated | Each copy is ineligible |
| TC3 | R2 | Unit | `total_results` does not equal the station array length | The payload is decoded | Decoding throws incomplete and returns no stations |
| TC4 | R2 | Unit | Every station is ineligible | The payload is decoded | Decoding throws incomplete |
| TC5 | R3 | Unit | Two eligible stations share an ID and a third is eligible with a new ID | The payload is decoded | Two stations remain and the first copy of the shared ID is kept |
| TC6 | R4 | Unit | Connector codes are J1772COMBO, TESLA, CHADEMO, J1772, and J3271 | Labels are requested | Labels are CCS, NACS, CHAdeMO, J1772 AC, and J3271 |
| TC7 | R5 | Unit | Network “ChargePoint”, 2 DC-fast ports, and CCS | The summary is built | The text is “ChargePoint · 2 DC-fast ports · CCS” |
| TC8 | R6 | Unit | The bundled snapshot is older than the downloaded snapshot, and both are version 1 and non-empty | The provider chooses a snapshot | The downloaded snapshot is used |
| TC9 | R6 | Unit | The downloaded file is empty or the wrong version | The provider chooses a snapshot | That file is ignored |
| TC10 | R7 | Unit | The download date is 30 days ago, and another is 29 days ago | Stale is evaluated | Only the 30-day snapshot is stale |
| TC11 | R7 | Unit | Stations are already loaded and the last automatic attempt was under an hour ago | A search loads chargers | No new download starts, and the existing stations are returned |

| TC12 | R8 | Unit | No stored preference | Evaluate dealer, non-dealer and unknown types | Only the dealer is excluded |
| TC13 | R8 | Unit | Exclusion off, then on | Evaluate a dealer each time | Allowed off and excluded on |
| TC14 | R8 | Unit | AFDC dealership record | Decode and snapshot round-trip | Facility type retained and station still catalog-eligible |
| TC15 | R8 | Unit | Old snapshot without facility type | Decode | Succeeds with unknown type |
| TC16 | R8 | Integration | Older downloaded snapshot and tagged bundled station with same ID | Load catalog | Bundled classification fills missing type |
| TC17 | R8 | Integration | Dealer, saved dealer, other and unknown chargers | Search nearby and route with each toggle state | Dealers excluded only when enabled; no saved-dealer bypass |
| TC18 | R8 | UI | Fresh install | Open Preferences, toggle off, relaunch | Starts on; explicit off persists |

TC12–TC15 are covered by the standalone checks. TC16–TC18 also require app-level validation.

TC1–TC6 are partly covered by `Tests/AFDCCatalogChecks.swift`.

## Sources

- Data: https://afdc.energy.gov/data_download
- Format: https://afdc.energy.gov/data_download/alt_fuel_stations_format
- API: https://developer.nlr.gov/docs/transportation/alt-fuel-stations-v1/all/
- API key signup: https://developer.nlr.gov/signup/

AFDC supplies data as-is. Attribution identifies the source and does not imply DOE or laboratory endorsement. The catalog covers the U.S. only and excludes Level 1 and Level 2-only stations. Station-level connector lists, network names, and DC-fast port counts do not guarantee 150 kW+, vehicle access, or live availability.

## Apple Maps charger identity and handoff

Opening search or saved-charger details looks up the Apple listing without delaying the initial food search. An existing Place ID is fetched with `MKMapItemRequest`; otherwise search nearby EV-charger POIs. Automatic matching requires an Apple Place ID, EV-charger category, distance at most 100 meters, and either the same normalized catalog name or an Apple name beginning with the network's whole words. Exactly one candidate must qualify. Ambiguity retains catalog details and offers **Find charger in Apple Maps**, searching near the address. No arbitrary nearest candidate is chosen.

A matched charger uses Apple's name in views that read `ChargerResult.name` and offers **Open in Apple Maps**, targeting the Place ID. Existing AFDC coordinates, connectors, food associations, and driving directions remain the catalog's. Saved stops retain their catalog name. Only the AFDC/coordinate-to-Place-ID mapping is persisted; fetched Apple names remain in memory for up to one day. Failed/ambiguous requests are retried after five minutes. Offline failures preserve a known place link, or the search fallback if no identity is known.

AFDC 422960 (Mick Morgans Restaurant, 973 Providence Hwy, Sharon) has the user-verified Apple Place ID `IFA41AE26F2AD73EF` (Red E). The user confirmed the exact place link opens correctly. No availability counts are fetched or shown in Feed My EV; the link caption says availability is provided where available.

Validation cases:
- Red E matches RED_E, but Red Earth does not; ChargePoint matches ChargePoint Network.
- Wrong network, missing names, nonfinite distances and distances over 100 meters do not qualify.
- Two qualifying chargers must not select either automatically; non-charger POIs and missing Place IDs are excluded.
- Opening the Sharon charger and its saved-stop details reaches the verified Red E place card.
- A resolved Apple name updates charger details and results without changing ranking, notes or food associations.
- Offline/failed lookup retains catalog details and a usable known link or search action.
- Closing details during lookup does not update a different charger; re-opening can retry cancellation.
- Relaunch retains identities, but fetches names afresh. No long-lived Apple-name cache is written.

Name/distance checks run with `swiftc FeedMyEVTrip/Models/ChargerPlaceMatch.swift Tests/ChargerPlaceMatchChecks.swift -o /tmp/charger-place-checks && /tmp/charger-place-checks`. Live MapKit matching and the Apple Maps handoff require device validation.

2026-12-07 simulator validation: live nearby search at the Sharon address returned AFDC 422960, and resolving its verified Place ID updated charger details to Red E. Captures are in `docs/screenshots/apple-maps-chargers/`. A temporary launch hook invoked the existing search/selection functions because desktop device control timed out; it was removed before committing. Opening the destination URL launched Maps, but first-run setup prevented verifying the place card or live status. Tap-through, saved-stop UI, automatic discovery of other stations, and offline behavior remain manual checks.

### Manufacturer-name dealership checks

- Ford, Chevy, Audi, BMW, Mercedes-Benz, Land Rover, Alfa-Romeo and VW names are excluded with the setting on, including unknown or PUBLIC facility types.
- Rockford, Oxford, Auditorium, Kiawah and Ramada must not match manufacturer substrings.
- Tesla Supercharger and Rivian Adventure Network remain eligible unless explicitly dealer-tagged; Toyota / Tesla still matches Toyota.
- Turning the setting off restores inferred dealerships. Saved candidates follow the same name rule; saved records are not deleted.
- These name/toggle cases are covered by the standalone catalog checks. Nearby and route UI behavior still needs device validation.
