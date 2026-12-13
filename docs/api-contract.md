# MAD to DAD demo API contract

The Flutter app now uses the development API implemented in the companion `DAD_Project` repository. The API runs inside the DAD desktop process and uses the same SQLite file as the desktop UI. It is a controlled classroom demo integration; it is not the terminal's production system and should not be exposed to the public internet.

## Configure and run

Start the DAD app with `LISTLINK_ENABLE_MOBILE_API=true` and set `LISTLINK_MOBILE_API_KEY` before launch. Bind it to the desktop's LAN address or `0.0.0.0:5097` using `LISTLINK_API_URL`. On Android, use the computer's reachable LAN IP, not `localhost`.

```powershell
flutter run --dart-define=LISTLINK_API_BASE_URL=http://192.168.1.20:5097 --dart-define=LISTLINK_API_KEY=your-demo-key --dart-define=LISTLINK_LISTER_ID=STAFF-L01
```

Use the actual PC IP and the same demo key configured in DAD. Allow the chosen port through Windows Firewall on the private test network. The current prototype uses plain HTTP for this isolated demo, and Android cleartext traffic is enabled for that reason. Do not use real customer information or a public network.

## Routes

All mobile routes require `X-ListLink-Api-Key`.

- `GET /api/v1/mobile/buyers` returns DAD's active customer list with buyer ID, name, address, and credit verification flag.
- `GET /api/v1/mobile/fish-items` returns fish IDs/names and default prices per kg and tub.
- `POST /api/v1/mobile/listings` validates and saves one sale line; response includes the DAD-generated receipt number and saved timestamp.
- `GET /health` reports API readiness and is used as a non-secret connectivity check.

The app sends the selected server buyer and fish IDs, `lister_id`, sale type, quantity, unit, unit price, and seller source. Wholesale sends `tub`; retail sends `kg`. A client-generated UUID is retained across retries for identical details, so a lost response does not create a second transaction. The app shows a receipt only after a confirmed `saved` response. MAD may show and print the buyer's stated cash, credit, or partial-credit plan, but that declaration is not part of this API request or persisted in DAD.

## Data and limitations

The DAD test catalog is seeded demo data. Byahedor names in the MAD dropdown are demonstration values; confirm actual identifiers with the team and update the selector before using test scenarios that depend on byahedor records. DAD currently accepts a source string but does not perform commission calculations. Cash or credit payment stays with the cashier desktop workflow. The lister's payment-plan note is unconfirmed, appears only on the immediate MAD receipt, and is not available in DAD history. Only buyers marked credit-verified can select credit plans; the cashier still checks eligibility and records the actual payment. No offline queue is implemented.

The shared demo key is not individual staff authentication, HTTP is not encrypted, and the seed catalog is not production data. The API must stay on a trusted private lab network for this project. Production use requires a secure server/API deployment, TLS, per-user authentication and role checks, and an approved data migration/integration plan.

## Listing history and corrections

`GET /api/v1/mobile/listings?lister=STAFF-L01` returns that lister's confirmed mobile receipts, newest first, including buyer, fish, quantity, unit, price, seller source, and save time. MAD loads them at startup and when opening Records. The existing shared classroom key is required for both history and correction requests.

`POST /api/v1/mobile/corrections` accepts a proposed change to one field on a mobile receipt. Valid fields are `quantity`, `unit_price`, `buyer_id`, and `fish_item_id`. Buyer and fish replacements must be existing catalog IDs. A successful response contains the request ID and `Pending` status.

```json
{"receipt":"CF-example","lister":"STAFF-L01","field":"quantity","replacement":"3","reason":"Recounted three tubs"}
```

The cashier's **Review → Listing corrections** window records approval or rejection. SQLite keeps the original and proposed values, reason, lister, reviewer's Windows username, timestamps, and decision. Approval updates the sale and audit record in one transaction. A changed original value or an existing payment prevents approval.
