# Proposed lister API contract (for administrator / developer review)

This is an integration draft, not a live endpoint specification. Confirm the existing database schema, authentication, buyer identifiers, field names, and authorization with the terminal's system administrator before implementing it. Do not point a prototype at production records.

## Suggested flow

1. The lister signs in with an individual account. The server, not only the phone UI, enforces the `lister` role.
2. The app loads authorized buyers and fish items from the server. Buyer selection uses the stable buyer ID, not a typed free-text name.
3. Before sending, the app creates a client-generated UUID and shows a review screen.
4. The app sends one HTTPS JSON request. The server validates the user, buyer, units, required fields, and duplicate key; calculates or verifies the amount; writes the listing and receipt number; and returns the saved record.
5. The app displays “Saved” and the receipt only after the server returns a confirmed record. If the response is missing or unsuccessful, the UI shows “Not confirmed” and allows the same idempotency key to be retried safely. The app must not claim success or store an offline listing.
6. The buyer takes the receipt to the cashier. The cashier's desktop workflow records cash or credit against the transaction. The lister app does not accept payment.

## Example request

```json
{
  "client_transaction_id": "4db97dcb-2e86-4be2-8cb5-3e33a48128bd",
  "buyer_id": "BUY-1042",
  "sale_type": "wholesale",
  "fish_item_id": "FISH-012",
  "quantity": 3,
  "unit": "tub",
  "unit_price": 1850.00,
  "seller_source": "terminal",
  "byahedor_id": null
}
```

## Example confirmed response

```json
{
  "transaction_id": "TX-20261201-000184",
  "receipt_number": "CF-20261201-000184",
  "client_transaction_id": "4db97dcb-2e86-4be2-8cb5-3e33a48128bd",
  "buyer_id": "BUY-1042",
  "sale_type": "wholesale",
  "fish_item_id": "FISH-012",
  "quantity": 3,
  "unit": "tub",
  "unit_price": 1850.00,
  "amount": 5550.00,
  "lister_id": "STAFF-008",
  "saved_at": "2026-12-01T02:15:32+08:00",
  "status": "saved"
}
```

## Suggested endpoints

- `GET /api/v1/mobile/buyers?query=...` — authorized buyer lookup, with stable IDs and any approved credit-verification flag.
- `GET /api/v1/mobile/fish-items` — allowed fish item list and identifiers.
- `POST /api/v1/mobile/listings` — create or return the existing record for a repeated `client_transaction_id`.
- `GET /api/v1/mobile/listings?from=...&to=...&query=...` — lister's read-only retrieval scope.
- `POST /api/v1/mobile/correction-requests` — submit a reason and proposed field change for administrator review; this does not edit the listing.

The actual route names and payload above are suggestions to discuss with the authorized system owner. Protect the API with TLS, individual authentication, server-side role checks, audit timestamps, and duplicate protection. Keep payment records in the cashier module and link them to the server-issued transaction ID.
