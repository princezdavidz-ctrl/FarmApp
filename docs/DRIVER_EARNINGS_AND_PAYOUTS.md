# Driver Earnings and Payout Ledger

## Purpose

This module records agreed driver delivery fares, calculates the net amount after an explicitly entered platform commission, provides drivers with a read-only earnings statement, and lets the central CRM administrator review and reconcile payouts.

It deliberately does not invent a fare schedule, commission percentage, distance rate, waiting fee, or cancellation fee. Finance must enter the agreed gross fare and commission amount for each completed delivery.

## Data model

The `driver_earnings` ledger stores one immutable delivery reference per completed transport request. A separate `driver_earning_audits` table records the actor, action and metadata for each finance state change. The earning ledger stores:
- Transport request and assigned driver.
- Gross fare, commission amount and net driver amount.
- Currency (KES for the initial release).
- Workflow status: `pending_review`, `approved`, `paid`.
- Creator, approver, approval time, payout recorder, payout time.
- Unique external payout reference and finance note.

The unique transport-request constraint prevents a delivery being paid twice through duplicate earning records. Payout references are unique across the ledger.

## Workflow

1. Driver completes a transport request using the existing delivery workflow.
2. A central CRM administrator opens Finance → Driver earnings & payouts.
3. The eligible-deliveries queue shows completed jobs without a fare record.
4. Finance enters the agreed gross fare and commission in KES. The backend calculates net = gross − commission and creates a `pending_review` entry.
5. A central CRM administrator approves the entry. It becomes `approved` and is visible to the driver as approved but unpaid.
6. Finance performs the payout using the separately approved payment process, then records the confirmed M-Pesa transaction reference. The entry becomes `paid`.
7. The driver app displays gross, commission, net, status and payout reference.

All finance actions are restricted to the global CRM administrator and are written atomically to the dedicated `driver_earning_audits` ledger. Drivers can read only records belonging to their own driver profile.

## API

- `GET /api/v1/animal-drivers/earnings` — driver summary and paginated personal ledger.
- `GET /api/v1/crm/admin/driver-earnings/eligible-deliveries` — completed deliveries awaiting fare entry.
- `GET /api/v1/crm/admin/driver-earnings` — ledger and finance totals.
- `GET /api/v1/crm/admin/driver-earnings/eligible-deliveries` — completed jobs without an earning entry.
- `POST /api/v1/crm/admin/driver-earnings/deliveries/{transportRequest}` — record agreed gross fare and commission.
- `PATCH /api/v1/crm/admin/driver-earnings/{earning}/approve` — approve a pending entry.
- `PATCH /api/v1/crm/admin/driver-earnings/{earning}/mark-paid` — record payout reference after an actual successful transfer.

## Financial and operational safeguards

- Only completed deliveries assigned to a driver are eligible.
- The backend locks the transport request and enforces a unique earning row.
- Commission cannot exceed gross fare; net is calculated server-side.
- An earning must be approved before it can be marked paid.
- A unique payout reference is required before marking paid.
- The mark-paid endpoint records a payout that Finance has already completed elsewhere. It does not initiate an M-Pesa B2C transfer, move money, or prove settlement with Safaricom.
- KES is the only supported currency in this first iteration.
- No fare/commission policy is assumed; rates remain a Finance/business decision.
- No earnings are generated automatically until Finance records the agreed fare.

## Deferred follow-up

- A formally approved fare card by service type, distance, load, waiting time and cancellation.
- Configurable commission rules and effective dates.
- Bulk payout batches and actual M-Pesa B2C integration, reconciliation and reversals.
- Driver payout account verification and change controls.
- Statements export (PDF/CSV), date filters and pagination in the Driver UI.
- Additional currencies and tax/withholding treatment where required.

## Deferred final QA

Do not treat this feature as tested. Final QA must cover:
- Driver ownership isolation and global-admin-only finance controls.
- Only completed, assigned deliveries in the eligible queue.
- Duplicate/concurrent fare recording and unique payout reference.
- Commission greater than gross rejection and decimal rounding.
- Pending → approved → paid transition restrictions.
- Audit log creation for every finance action.
- Driver summary aggregation and status rendering.
- Migration order, foreign keys and PostgreSQL compatibility.
- CRM responsive workspace and Flutter UI compile/runtime.

No tests, merge, production migration, deployment, live M-Pesa payout or production credential change was performed.
