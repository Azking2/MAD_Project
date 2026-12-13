# MAD Project — Landing Ledger

## Current lister transaction flow

One receipt can contain one or more fish lines. Each line stores its own catalog fish, quantity, unit (`kg`, `tub`, or `banyera`), and unit price; no weight or container conversion is inferred. The DAD mobile API writes all lines under one sale transaction and returns that receipt in listing history. The lister screen defaults to one fish line and can add more, so one-fish entries remain supported. Seller source is currently set to terminal stock by the app. Receipt printing requests a compact 80 mm paper size with height based on the receipt contents. MAD sends the buyer's requested cash, credit, or partial-payment plan with the listing. The cashier records the actual cash received or approves full credit in DAD.

Flutter/Dart Android app for the City Fish Landing Terminal lister workflow. The app is wired to the development API in the companion [DAD_Project](https://github.com/Azking2/DAD_Project) repo. New listings use buyer/fish records returned by DAD and are written by DAD into the same SQLite database the desktop application opens.

## Connected MAD–DAD architecture

The diagram shows how the MAD Android app and DAD desktop app exchange listings and related data through the classroom development API and shared SQLite database.

![Architecture diagram showing the MAD Android app communicating with the DAD desktop app through the development API and shared SQLite database](docs/architecture/listlink-mad-dad-architecture.png)

## Run the connected demo

### Pair the Android app on Windows

1. Pull both repositories. In **DAD_Project**, open `builds\win-x64\ListLink.Desktop.exe` and keep the cashier open.
2. Start an Android emulator in Android Studio or connect a USB debugging phone and authorize the PC.
3. Open PowerShell in **MAD_Project** and run the launcher:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-ConnectedDemo.ps1
   ```

   The execution-policy option applies to this PowerShell process. With the cashier already running on port 5097, the launcher checks its API and rebuilds and installs Landing Ledger with the saved pairing. Add `-DeviceId emulator-5554` if multiple devices are connected. Use `flutter devices` to find the actual device ID. If you want the launcher to build and start DAD from a checkout in another location, add `-DesktopProject 'C:\path\to\DAD_Project'`.
4. Open **New list** and look for **Connected to the DAD demo database**. Submit a demo listing and find its receipt in the cashier's **Lister listings**.

### Local lister sign-in

| Demo lister | Staff ID | PIN |
| --- | --- | --- |
| Demo Lister 01 | STAFF-L01 | 1001 |
| Demo Lister 02 | STAFF-L02 | 1002 |
| Demo Lister 03 | STAFF-L03 | 1003 |

Sign in when the app starts. Account shows the active lister, connection status, and a sign-out action. Each account loads its own Records. Use **Filter dates** in Records to narrow the history by transaction date. These local PINs are for the classroom demo. The DAD API still uses the workstation pairing key.

### Reopen or rebuild the mobile app

For everyday testing, open the cashier EXE and tap **Landing Ledger** on the emulator. The installed build keeps its pairing across restarts. For a USB debugging phone, rerun the launcher after reconnecting the phone to restore ADB forwarding.

After changing Flutter code, rerun the launcher or use this PowerShell command for hot reload on the emulator. This example assumes you have paired once on port 5097 and the cashier is running:

```powershell
flutter run -d emulator-5554 --dart-define-from-file="$env:LOCALAPPDATA\ListLinkDAD\android-pairing-5097.json" --dart-define=LISTLINK_ANDROID_EMULATOR=true
```

Plain `flutter run` installs a build without the API address and key. If **New list** asks you to pair the app, rerun one of the commands above. The emulator build connects to the PC using `10.0.2.2`. Each Windows user has a local pairing file and demo database under `%LOCALAPPDATA%\ListLinkDAD`.

### Phone over trusted Wi-Fi

1. Start DAD on the Windows PC with the mobile API enabled. Configure `LISTLINK_ENABLE_MOBILE_API=true`, `LISTLINK_MOBILE_API_KEY` (a shared classroom demo key), and `LISTLINK_API_URL=http://0.0.0.0:5097`. The API and desktop must use the same DAD database path.
2. Find the PC's private LAN IPv4 address with `ipconfig`. Connect the Android phone and PC to the same trusted Wi-Fi. Allow TCP 5097 through Windows Firewall for the Private network.
3. From this folder, run:

   ```powershell
   flutter pub get
   flutter run --dart-define=LISTLINK_API_BASE_URL=http://192.168.1.20:5097 --dart-define=LISTLINK_API_KEY=your-demo-key
   ```

   Replace the example IP with the PC's actual LAN IP and use the exact same key as DAD. Do not use `localhost` on a physical phone. See [docs/api-contract.md](docs/api-contract.md) for configuration and the security boundary.

If `LISTLINK_API_BASE_URL` or `LISTLINK_API_KEY` is missing, catalog loading and listing submission stay disabled and the app shows a connection error. The app never makes up a receipt: it displays a saved receipt only after a successful server response. A retry with identical details reuses its UUID idempotency key.

## What the app does

- Loads buyer IDs/names and fish IDs/names/prices from the DAD database.
- Refreshes the buyer and fish catalog when opening **New list**; a manual refresh action is also available so customer changes made in DAD become selectable without restarting MAD.
- Captures one or more fish lines, selected buyer, price, and a buyer-declared payment plan for cashier review.
- Reviews the details, calculates the line total, and sends a server-confirmed listing to DAD.
- Shows DAD's receipt number after confirmation; the receipt can show the buyer-declared payment plan, and the cashier's recorded payment or credit status appears in Records.
- Reloads confirmed mobile receipts for the configured lister from desktop SQLite at startup and when opening Records. Recent duplicate warnings use this history.

## Current demo constraints

- DAD supplies seed/demo data, not the terminal's live buyers or production records.
- DAD's shared API key and HTTP are classroom demo controls only. The Android manifest permits cleartext HTTP for the trusted local-network test. Do not expose this API publicly or use real customer data.
- No offline queue or commission calculation. MAD offers credit requests for buyers marked credit-verified. The cashier makes the final decision in DAD.
- For a production deployment, replace the demo key/HTTP with individual sign-in, role enforcement, TLS, and an approved server/database integration.

## Related repositories

- MAD Flutter app: <https://github.com/Azking2/MAD_Project>
- DAD desktop app and API: <https://github.com/Azking2/DAD_Project>

## Verify the client request mapping

With Dart installed, run `dart --enable-asserts tool/mobile_api_client_smoke.dart`. This starts a local test endpoint and checks catalog parsing, API-key header use, the wholesale `tub` unit, request IDs, and parsing the server-issued receipt. The DAD repository's `dotnet test` suite also verifies an API listing is persisted into SQLite and read by a new desktop database context.

## December 8, 2026 integration changes

| Change | Why |
| --- | --- |
| Added `Start-ConnectedDemo.ps1` to select an authorized Android device, build and launch the cashier when its port is free, check access to the buyer catalog, and launch Flutter with matching settings. | A plain mobile launch could leave the URL and key unset. Both selectors then stayed empty, and retrying could never supply the missing settings. |
| The launcher stores the per-port URL and generated key in `%LOCALAPPDATA%\ListLinkDAD\android-pairing-<port>.json` and uses ADB reverse forwarding to the PC loopback address. Use `-Port` if the default port is occupied by another service. | The same pairing can be reused across launches. An emulator or USB debugging phone can reach the cashier without a LAN address or firewall change. |
| **New list** now explains how to pair an unconfigured app, shows when catalogs are loading, and disables **Review listing** during loading or after a catalog error. **Account** displays the catalog connection status or error. | Listers can tell when the buyer and fish selectors are ready and what to do when they are empty. |
| The form identifies which buyer or fish selection is missing. Quantity and unit price must be positive and finite, and unit price accepts up to two decimal places. | Listers can correct the specific field before review, and the price they review matches the price sent to the cashier. |
| Removed the inactive overflow button from the shared header. | It suggested a settings action even though pairing happens through the launcher. |

The companion cashier now refreshes its open window after a successful SQLite save, explains that behavior on its dashboard, and stops the API once on exit so it can restart cleanly. DAD already owned the SQLite database and receipt numbers. The December 9 update below adds server-backed Records and durable retry IDs.

### End-to-end verification

On December 8, 2026, a lister using the Pixel 5 emulator submitted two tubs of Bangus at ₱125 each for Demo Buyer 1042. MAD displayed receipt `CF-20261208-4BC7D5DA`. The open cashier window automatically showed the same receipt with ₱250.00 awaiting payment. The receipt was still visible after restarting the cashier, and closing the cashier released its process. This sale used a disposable SQLite database. The apps were then launched against the normal cashier database and MAD loaded its buyer and fish catalogs.

All eight desktop tests passed, the Dart API client smoke test passed, and `flutter analyze` reported no issues. The end-to-end test used an Android emulator. Testing a physical phone over the presentation Wi-Fi remains pending.

## December 9, 2026 workflow updates

Android reserves a retry ID in device storage before sending a listing. Re-entering the same sale after a lost confirmation reuses the ID even after restarting the app. Changing the listing details creates a different submission. Invalid or incomplete API responses now show a retryable error. A sale still needs a cashier connection.

Confirmed receipts and duplicates from earlier sessions now use the cashier's history. **Print receipt…** opens the Android system print dialog from the confirmation or from Records. A printer or Save as PDF destination depends on the installed Android print services.

For administrator review, close any running cashier, then run these commands from the MAD folder in PowerShell. Use a separate review key known to the reviewer. The launcher supplies the mobile pairing key independently.

```powershell
$env:LISTLINK_ADMIN_KEY = [System.Net.NetworkCredential]::new('', (Read-Host 'Administrator review key' -AsSecureString)).Password
.\Start-ConnectedDemo.ps1
```

On Android, open **Records**, select a receipt, and choose **Request a correction**. On Windows, open **Review → Listing corrections**, select the row, enter the review key, and approve or reject it. Reopen **Records** to see an approved change.
