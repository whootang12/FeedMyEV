# Boston–Pennington simulator capture

Captured on iPhone 17, iOS 27.2, using a Debug simulator build of the local working tree based on `50506b9`.

These screenshots include the uncommitted sparse-route continuation and coverage-count changes. They do not represent the code currently committed in PR #10. The screenshot commit contains images, this note, and Xcode target exclusions only.

Search: Boston, MA → Pennington, NJ; stop window 90–150 minutes; maximum driving detour 5 minutes; maximum walk 5 minutes. The simulator showed All food types and All connectors. Existing simulator favorites/settings/cache were retained. This is not a reproduction of the user's exact device configuration.

- `01-results-map.png`: first results visible while automatic checks continued; other chargers hidden.
- `02-coverage.png`: after continuation, 21 of 63 candidate chargers checked, 8 qualifying; 26 pending food checks, 16 pending driving checks, 13 outside the stop window. Some checks did not finish. Manual continuation remains available.
- `03-other-chargers.png`: Show other chargers enabled; gray pins visible without changing the counts.

Verified the actual app UI and live MapKit search. No claim is made that all candidates were checked, that physical-device behavior is validated, or that the run validates contacts/calendar permissions. Contacts access was declined for this capture.
