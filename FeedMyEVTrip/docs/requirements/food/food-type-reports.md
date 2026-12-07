# Food-type reports

Status: Implemented

Code: `FeedMyEVTrip/Services/FoodTypeReportService.swift`, `FeedMyEVTrip/Features/Search/ReportFoodTypeView.swift`, `FeedMyEVTrip/Features/Settings/FoodTypeReportsView.swift`, `FeedMyEVTrip/Features/Search/FoodDetailsView.swift`

When a restaurant's food type looks wrong, the person reports it from the restaurant's details. The report goes to a Google Sheet they own, so the chain lists in [food types](food-types.md) can be corrected later.

## Requirements

### R1. Reporting

Food details has a Report wrong food type button below the food types. It opens a sheet showing the place, the types it's listed as, and how they were decided. The person can choose the types it should be (optional, several allowed) and enter a reason. Send is enabled when a report URL is set and there is a reason or at least one chosen type.

### R2. What is sent

Each report is posted as JSON with: a report ID, the time in ISO 8601, name, address, latitude, longitude, Apple Maps place ID, Apple Maps category, the app's types, how they were decided, the suggested types, the reason, an Apple Maps link, and the app version. Types are titles joined by commas.

### R3. Destination

Reports go to the web app URL in `FeedMyEVTrip/Resources/FoodReportEndpoint.txt`, which is bundled into the app but ignored by git, so it never reaches the repository. A build made without that file has no built-in sheet. Preferences → Food Type Reports shows where reports go and can store a different https URL in the Keychain, which takes precedence; removing it returns to the built-in sheet. A URL bundled in the app can be read from the installed app, which is acceptable for personal TestFlight builds.

### R4. Delivery

A report counts as sent only when the web app answers with a 2xx status and `{"ok": true}`. A report that can't be sent stays on the device. Waiting reports are sent in order when the app opens, when a URL is saved, when another report is sent, or with Send now in Preferences, stopping at the first failure. They can also be discarded.

## Report sheet

Reports go to the [FeedMyEV food-type reports sheet](https://docs.google.com/spreadsheets/d/13NKNhiEyEvelGsJREVcjPvY86XWqsDQJs4Fq6cuiyEM/edit). Its Apps Script web app URL is not written here, because anyone with it can add rows. Local builds bundle it from the git-ignored `FeedMyEVTrip/Resources/FoodReportEndpoint.txt`; on a new checkout, create that file with the URL on one line.

## Setting up the sheet

1. Open or create a Google Sheet. The script adds any of these headers missing from row 1 of the first sheet: `reportedAt`, `name`, `address`, `latitude`, `longitude`, `appleMapsID`, `appleMapsCategory`, `appTypes`, `recognizedBy`, `suggestedTypes`, `reason`, `appleMapsURL`, `appVersion`, `id`.
2. Choose Extensions → Apps Script and replace the code with:

   ```javascript
   /** @OnlyCurrentDoc */
   const HEADERS = ['reportedAt', 'name', 'address', 'latitude', 'longitude', 'appleMapsID',
     'appleMapsCategory', 'appTypes', 'recognizedBy', 'suggestedTypes', 'reason',
     'appleMapsURL', 'appVersion', 'id'];

   function doPost(e) {
     const report = JSON.parse(e.postData.contents);
     const sheet = SpreadsheetApp.getActiveSpreadsheet().getSheets()[0];
     // Add any missing headers after the existing ones, so a sheet with its own columns still works.
     let headers = sheet.getLastColumn() > 0
       ? sheet.getRange(1, 1, 1, sheet.getLastColumn()).getValues()[0].map(String)
       : [];
     const missing = HEADERS.filter(h => !headers.includes(h));
     if (missing.length) {
       sheet.getRange(1, headers.length + 1, 1, missing.length).setValues([missing]);
       headers = headers.concat(missing);
     }
     const ids = sheet.getRange(1, headers.indexOf('id') + 1, sheet.getLastRow()).getValues().flat();
     if (!ids.includes(report.id)) {
       sheet.appendRow(headers.map(h => report[h] ?? ''));
     }
     return ContentService.createTextOutput(JSON.stringify({ ok: true }))
       .setMimeType(ContentService.MimeType.JSON);
   }
   ```

   The ID check keeps a retried report from adding a second row. Headers can be reordered, and other columns are left alone.
   `@OnlyCurrentDoc` limits the script's permission to this one sheet instead of all your spreadsheets.
3. Choose Deploy → New deployment → Web app. Execute as **Me**, and set access to **Anyone**. Choose Deploy.
4. Google asks you to authorize access. Choose Authorize access and your account. Because the script is your own and unreviewed, Google shows “Google hasn’t verified this app”: choose Advanced, then Go to (your project name) (unsafe), then Allow. Copy the web app URL.
5. After changing the script later, choose Deploy → Manage deployments, edit the deployment, and choose New version; the URL stays the same.
6. Put the URL on one line in `FeedMyEVTrip/Resources/FoodReportEndpoint.txt` and build, or paste it into Preferences → Food Type Reports and tap Save URL.

Anyone with the URL can add rows, so keep it private. It is never stored in the repository.

## Test cases

| ID | Covers | Type | Given | When | Then |
| --- | --- | --- | --- | --- | --- |
| TC1 | R1 | Unit | A URL is set, no reason, no chosen types | The sheet is shown | Send is disabled |
| TC2 | R2 | Unit | A report for “Dunkin’” suggesting Coffee & cafés | The payload is built | `suggestedTypes` is “Coffee & cafés” and the Apple Maps link has the coordinate and name |
| TC3 | R3 | Unit | “http://example.com” is entered | It is saved | It fails as invalid and nothing is stored |
| TC7 | R3 | Unit | The bundled file has a URL and a different URL is saved | The endpoint is read, then the saved URL is removed | The saved URL first, then the bundled URL |
| TC4 | R4 | Integration | The web app returns a Google sign-in page | A report is sent | It stays waiting |
| TC5 | R4 | Integration | Two reports are waiting and the first fails | Waiting reports are sent | Both stay waiting, in order |
| TC6 | R4 | Integration | One report is waiting and the network returns | The app opens | The report is sent and the waiting count is 0 |
