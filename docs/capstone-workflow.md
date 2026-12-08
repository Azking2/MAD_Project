# Capstone workflow and prototype decisions

## Current process described in the study

1. Selling runs during the listers' duty, roughly 1:00 AM to 7:00 AM. Buyers select fish that has arrived; laborers carry tubs to buyers.
2. Listers write buyer name, fish, quantity, and price on paper. Wholesale is counted/priced by tub; retail by kilo. Separate sheets are used for wholesale and retail. Byahedors keep separate sheets, and the terminal receives 10% of their sales.
3. The lister gives the buyer a receipt. In the current process, the buyer may pay cash to the lister or buy on credit (utang); only verified buyers may use credit.
4. At duty end, the lister hands sheets and cash to the encoder/cashier. The cashier reconciles cash and sheets, then enters transactions into the desktop system. Only the two administrators can edit system records.
5. Quantity mistakes and wrong buyer names are reported concerns. The study notes the staff estimate of 4-6 such errors per month is unmeasured. Disputes may be checked against receipts, staff recollection, and authorized camera footage.

## Proposed process in the detailed capstone

The lister records each sale on a handheld device and saves it to the main database over the internet. The lister gives the buyer a receipt; the buyer brings that receipt to the cashier, who records cash or credit in the desktop system. The lister no longer collects payment in this proposed flow. There is no offline mode: an unconfirmed save is not recorded. Listers and cashiers cannot edit a saved listing/payment under the proposed correction rule; an administrator records the original and revised value, actor, time, and reason. The correction rule itself still needs administrator confirmation.

The Canva proposal describes Android with Flutter/Dart, Visual Studio Code, an HTTPS/JSON API, a PHP test service, and PostgreSQL for testing. The existing production database technology and its compatibility are not yet established. The proposal also calls for duplicate warnings, correction requests, administrator review, and retained audit history.

## Prototype decisions

- Lister entry captures a stable buyer ID, wholesale/retail type, unit-specific quantity and price, fish, and terminal/byahedor source.
- Buyer lookup is selection-based with an ID and locality shown, to reduce wrong-name attribution.
- A review step recalculates the amount and warns about a recent same-buyer/fish/type match before submission.
- Receipt details are shown for the buyer to take to the cashier. Payment collection and payment recording stay out of this lister prototype.
- Saved listings are read-only. A lister may submit a correction request, while approval/audit is reserved for an administrator workflow.
- For the DAD classroom integration, the mobile app loads fictional seeded buyers/fish from the companion DAD demo database and posts to its development API. The app shows confirmed saves only after DAD returns the saved record. This does not connect to real buyer data or the terminal production database.
- The first prototype supports one fish item per listing/receipt. Confirm whether terminal receipts need multiple item lines before controlled evaluation.
- Printer integration remains an open task. The DAD demo API connection is implemented, but its shared-key/plain-HTTP setup and demo IDs are classroom-only; production endpoint, authentication, and permissions require authorized confirmation.

## Scope exclusions kept out of the lister app

Inventory/catch monitoring, payroll, accounting/tax processing, online orders, online payments, and fish distribution are outside the capstone scope. App evaluation should compare paper-plus-desktop and mobile submission using first-pass field accuracy, wrong-buyer assignment, and matched end-to-end recording time; failed and interrupted attempts should be logged too.

## Source locations

- `Finals_Activity_4.pdf`: process and proposed rules, printed pages 3-5; objectives and measures, pages 6 and 25; validation and integration requirements, pages 19-22; privacy requirements, page 26.
- `City Fish Landing Terminal — Mobile App Proposal.pdf`: proposed technologies and features, pages 3-4; users and boundaries, page 5.
