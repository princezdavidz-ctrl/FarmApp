# Buyer purchase lifecycle and supplier stock integration

## Pig marketplace purchase requests

- Buyer purchase requests retain their existing request IDs and statuses.
- When a farm accepts a pending pig request, the backend locks the listing and inquiry in a database transaction, verifies the remaining listing quantity, and deducts the requested quantity.
- A request that cannot be fulfilled from the remaining quantity is rejected with a conflict response; no partial acceptance occurs.
- A farm may decline a pending request without changing stock.
- If a farm cancels an already accepted request by changing it to rejected, the previously reserved quantity is returned to the listing. A reservation marker prevents historical accepted requests (created before this stock-reservation workflow) from incorrectly restoring stock.
- Accepted requests may be completed. Rejected and completed requests are terminal.
- Repeating the current status is idempotent and does not reserve or release stock twice.
- Purchase request unit price and currency are snapshotted at request time so later listing edits do not rewrite the buyer's historical estimate.
- The Buyer app shows the request reference, estimated total, request progress, and existing delivery/driver milestones. It opens order history after a successful request and refreshes statuses while that page is active.

## Supplier product orders

Supplier products published by approved, subscribed suppliers are available through the existing public `GET /api/v1/animal-products` endpoint. Authenticated buyers can create purchase requests for those products.

New endpoints:

- `GET /api/v1/marketplace/buyer/supplier-orders` — buyer order history.
- `POST /api/v1/marketplace/animal-products/{product}/orders` — create a supplier purchase request.
- `POST /api/v1/marketplace/buyer/supplier-orders/{order}/cancel` — cancel a request while it is still pending.
- `GET /api/v1/animal-suppliers/orders` — supplier incoming order queue.
- `PATCH /api/v1/animal-suppliers/orders/{order}/status` — supplier accepts, rejects, completes, or cancels an order.

The `supplier_product_orders` table snapshots quantity, unit price, currency, and unit at request time. New requests are pending and do not reserve stock. The Supplier app's Buyer Orders screen lets suppliers review buyer details and accept or decline pending requests.

On acceptance, the backend locks the order and supplier product, rechecks active status and available stock, and deducts the accepted quantity in one transaction. If an accepted order is cancelled by the supplier, its reserved quantity is restored transactionally. Completed and rejected orders are terminal. Repeated status submissions do not apply stock movements twice.

## Buyer and supplier app behavior

- Buyer marketplace now has Livestock and Farm supplies catalogue sections.
- Buyers can search supplier products, review unit pricing and available stock, submit purchase requests, view order history, filter by status, and cancel pending requests.
- Buyer order history refreshes automatically while open.
- Supplier app has a Buyer Orders navigation section with buyer contact, quantity, order value, and actions to accept/reserve, decline, complete, or cancel/restock.
- Supplier app refreshes incoming orders alongside existing transport polling.

## Important scope limits

- A pending request is not a stock reservation. Stock is reserved only when the supplier accepts.
- A supplier product order does not yet include a delivery/transport booking workflow. Existing pig delivery tracking remains available through the livestock request history.
- Supplier product orders currently use the existing supplier product catalogue and do not create M-Pesa charges or automatic payment settlement.
- Existing historical pig inquiries have null price snapshots; the Buyer API falls back to the current listing price for those records.
- No production database migration or deployment has been run.
- Automated tests, CI, branch synchronization, and merge are deferred to the final project phase.

## Final QA checklist

- Two concurrent acceptances cannot oversell the same supplier product or pig listing.
- Repeated accept/reject/complete/cancel requests do not double-decrement or double-restore stock.
- A rejected pending request does not change stock.
- Cancelling an accepted supplier order restores exactly the reserved quantity.
- Buyer A cannot read or cancel Buyer B's supplier order.
- Supplier A cannot read or update Supplier B's order.
- Inactive products and expired/unapproved supplier accounts cannot receive new requests.
- Historical price snapshots remain unchanged after catalogue price edits.
- Buyer history refresh, status filters, cancellation, and request references remain consistent.
- Supplier order queue refreshes and stock indicators update after accept/cancel.
