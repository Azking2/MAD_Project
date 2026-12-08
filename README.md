# MAD Project — Landing Ledger

Flutter/Dart Android app for the City Fish Landing Terminal lister workflow. The app is wired to the development API in the companion [DAD_Project](https://github.com/Azking2/DAD_Project) repo. New listings use buyer/fish records returned by DAD and are written by DAD into the same SQLite database the desktop application opens.

## Run the connected demo

1. Start DAD on the Windows PC with the mobile API enabled. Configure `LISTLINK_ENABLE_MOBILE_API=true`, `LISTLINK_MOBILE_API_KEY` (a shared classroom demo key), and `LISTLINK_API_URL=http://0.0.0.0:5097`. The API and desktop must use the same DAD database path.
2. Find the PC's private LAN IPv4 address with `ipconfig`. Connect the Android phone and PC to the same trusted Wi-Fi. Allow TCP 5097 through Windows Firewall for the Private network.
3. From this folder, run:

   ```powershell
   flutter pub get
   flutter run --dart-define=LISTLINK_API_BASE_URL=http://192.168.1.20:5097 --dart-define=LISTLINK_API_KEY=your-demo-key --dart-define=LISTLINK_LISTER_ID=STAFF-L01
   ```

   Replace the example IP with the PC's actual LAN IP and use the exact same key as DAD. Do not use `localhost` on a physical phone. See [docs/api-contract.md](docs/api-contract.md) for configuration and the security boundary.

If `LISTLINK_API_BASE_URL` or `LISTLINK_API_KEY` is missing, catalog loading and listing submission stay disabled and the app shows a connection error. The app never makes up a receipt: it displays a saved receipt only after a successful server response. A retry with identical details reuses its UUID idempotency key.

## What the app does

- Loads buyer IDs/names and fish IDs/names/prices from the DAD database.
- Captures one wholesale (per tub) or retail (per kg) fish line, selected buyer, price, and seller source.
- Reviews the details, calculates the line total, and sends a server-confirmed listing to DAD.
- Shows DAD's receipt number after confirmation; the buyer takes the receipt to the cashier for payment recording in the desktop app.
- Keeps the current session's confirmed listings in memory for the Records screen. Restarting MAD clears that local view; DAD still retains the transactions.

## Current demo constraints

- DAD supplies seed/demo data, not the terminal's live buyers or production records.
- DAD's shared API key and HTTP are classroom demo controls only. The Android manifest permits cleartext HTTP for the trusted local-network test. Do not expose this API publicly or use real customer data.
- The configured `STAFF-L01` is the DAD demo lister. Byahedor dropdown names are placeholders and must be confirmed before relying on them in evaluation.
- One fish item per listing, no offline queue, no payment entry from the lister, and no commission calculation.
- For a production deployment, replace the demo key/HTTP with individual sign-in, role enforcement, TLS, and an approved server/database integration.

## Related repositories

- MAD Flutter app: <https://github.com/Azking2/MAD_Project>
- DAD desktop app and API: <https://github.com/Azking2/DAD_Project>

## Verify the client request mapping

With Dart installed, run `dart --enable-asserts tool/mobile_api_client_smoke.dart`. This starts a local test endpoint and checks catalog parsing, API-key header use, the wholesale `tub` unit, request IDs, and parsing the server-issued receipt. The DAD repository's `dotnet test` suite also verifies an API listing is persisted into SQLite and read by a new desktop database context.
