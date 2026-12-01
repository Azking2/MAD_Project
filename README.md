# MAD_Project

## Landing Ledger — lister mobile prototype

An Android-first Flutter/Dart prototype for recording City Fish Landing Terminal sales. It follows the capstone proposal's lister workflow and includes realistic demo buyers and sample transactions so the screens can be explored without access to the terminal database.

## Run the prototype

1. Install Flutter and Android Studio, then connect an Android phone with USB debugging or start an emulator.
2. From this folder, run `flutter pub get`.
3. Run `flutter run`.

This source uses Flutter SDK widgets only. The app intentionally opens in **demo mode**. Its sample records stay in memory and are not sent to the terminal or any external service.

## Included flow

- Create wholesale listings measured and priced per tub, or retail listings measured and priced per kilo.
- Search the buyer master by name or buyer ID, then confirm the selected identity before saving.
- Record terminal stock or a named byahedor as the seller source.
- Calculate the line amount and show a possible duplicate warning for a recent match.
- Review the listing, simulate an HTTPS/JSON server confirmation, and create a receipt view.
- Give the buyer a receipt to take to the cashier. Payment collection and cash/credit recording remain outside the lister app, as described in the detailed capstone workflow.
- Search recent records and view them read-only. Listers can submit a correction request; only an administrator should approve and audit changes.
- Show that internet is required. There is no offline queue, and the prototype labels simulated saves so no one mistakes them for real database writes.

## Known integration decisions

- **Live API and database:** not connected. The capstone names a PHP HTTPS/JSON test service and PostgreSQL for testing, but the existing desktop database and API contract must be confirmed by an authorized administrator. See [docs/api-contract.md](docs/api-contract.md).
- **Receipt printing:** the prototype provides a print-ready receipt view. The printer model, Android print path, and any required pairing need to be confirmed before adding device printing.
- **Payment role:** the detailed capstone process says the cashier records cash or credit in the desktop system. A proposal slide mentions workers and cashiers and a possible workflow adjustment. Confirm this role boundary with terminal staff before deployment.
- **Buyer / fish master data:** sample names and items are fictional and must be replaced with authorized test data before evaluation.
- **Receipt line items:** the current prototype captures one fish item per listing/receipt. Confirm whether one buyer purchase should contain multiple fish lines; if so, add multi-line receipts before the controlled scenarios that use them.
- **Byahedor commission:** the seller source is captured; commission calculation is intentionally not performed in the lister prototype because the confirmed transaction rules do not define how it should be rounded or reported.

## Suggested evaluation scenarios

Use anonymized, administrator-verified cases for wholesale cash, wholesale credit, retail cash, retail credit, repeated submissions, and an interrupted connection. Add a multiple-line receipt case after the terminal confirms that such a receipt matches its process. Compare first-pass field accuracy, wrong-buyer assignment, incomplete tasks, and end-to-end time with the existing paper-plus-desktop process. Do not count demo-mode records as live integration evidence.
