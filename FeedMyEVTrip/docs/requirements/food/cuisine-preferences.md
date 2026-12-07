# Cuisine preferences

Status: Planned

Code: none yet. Saved chains and saved locations are specified in [saved restaurants](saved-restaurants.md); food types and hidden chains in [food types](food-types.md).

The person chooses cuisines they like or want to avoid, and results match. Apple Maps has no cuisine label, so the likely approach is searching by cuisine name ("Thai restaurant") around each charging spot, or reading cuisine from the proposed restaurant catalog in the [roadmap](../../ROADMAP.md).

## Requirements

### R1. Saved cuisines

The person can add and remove liked and avoided cuisines. The lists persist across launches and can be cleared.

### R2. Search use

Food matching a liked cuisine ranks after saved places and saved chains and ahead of other food. Food matching an avoided cuisine is left out unless it is a saved place or saved chain. The walking limit still applies.

### R3. No cuisines saved

With no cuisines saved, results are the same as today.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | The person adds "Thai" and then removes it | Preferences are read after each change | The cuisine is stored, then absent |
| TC2 | R2 | Unit | "Thai" is liked, and a Thai place and another place are equally close | Results are ranked | The Thai place comes first |
| TC3 | R2 | Unit | A liked cuisine matches one place beyond the walking limit | Results are filtered | That place is excluded |
| TC4 | R2 | Unit | "Burgers" is avoided and a saved chain serves burgers | Results are filtered | The saved chain still appears |
| TC5 | R3 | Unit | No cuisines are saved | Results are ranked | The order matches the current ranking |

Do not add these as passing tests until the feature exists.
