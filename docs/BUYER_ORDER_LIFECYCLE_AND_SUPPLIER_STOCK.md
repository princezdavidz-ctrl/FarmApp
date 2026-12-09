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


## Supplier product delivery and Driver coordination

Accepted supplier product orders can now be linked to the existing Driver transport workflow.

- The supplier can create one supplies transport request from an accepted supplier order.
- The transport request stores a unique nullable `supplier_product_order_id` foreign key. Existing livestock and general supplier transport requests remain compatible.
- Only the supplier account that owns the accepted order can create the linked request. Duplicate delivery requests are prevented by both a locked order check and a unique database constraint.
- The request uses the existing `service_type=supplies` driver matching, vehicle type, pickup/destination coordinates and radius. The Driver app already supports supplies-capable drivers and the existing accepted → in-transit → arrived → completed status sequence.
- The driver sees the product/order reference in the load description and uses the existing Driver job workflow. No parallel driver job type was introduced.
- Buyer order history receives the linked transport status, pickup and destination addresses, driver contact, and delivery confirmation. The Buyer app refreshes order/delivery information every 30 seconds while the delivery page is open.
- Buyer notifications are created when the supplier arranges delivery, a driver accepts, the delivery moves in transit, the driver arrives, delivery completes, or transport is cancelled.
- The supplier cannot close the supplier product order until its linked driver transport request is completed. The supplier must cancel an open transport request before cancelling the accepted order and restoring stock.

### Delivery lifecycle

1. Buyer submits supplier product request.
2. Supplier accepts; stock is reserved transactionally.
3. Supplier enters pickup/destination and vehicle details and dispatches the order.
4. Eligible Driver accepts the supplies request.
5. Driver updates progress: in transit → arrived → completed, with delivery confirmation.
6. Buyer sees driver and delivery updates in order history and notifications.
7. Supplier closes the order after the driver confirms delivery.

### Additional final QA

- A supplier cannot dispatch another supplier's order or a pending/rejected/completed/cancelled order.
- One supplier order cannot have two transport requests.
- Driver acceptance and progress notifications reach only the buyer who owns the linked supplier order.
- Buyer order history shows the current linked transport and driver data without exposing another buyer's order.
- Supplier order completion is rejected until the linked transport is completed.
- Supplier order cancellation is rejected until its linked transport has been cancelled.
- Existing livestock inquiry delivery linkage and unlinked supplier transport requests continue to work.
- Verify Driver matching, job acceptance, delivery milestones, Buyer refresh, and notification navigation end-to-end.


## Supplier preparation and ready-for-pickup stages

Supplier product orders now have an explicit operational handoff between acceptance and driver dispatch:

1. `pending` → supplier accepts; stock is reserved.
2. `accepted` → supplier starts preparation and packing (`preparing`).
3. `preparing` → supplier confirms packing is complete (`ready_for_pickup`).
4. `ready_for_pickup` → supplier can arrange the linked Driver delivery.
5. Driver completes delivery; supplier closes the order as `completed`.

The backend enforces the allowed transitions and requires a linked supplier order to be `ready_for_pickup` before creating a new transport request. Buyer notifications are emitted for preparation and ready-for-pickup changes. Cancelling an accepted, preparing, or ready-for-pickup order restores the reserved stock transactionally, provided any linked transport request has already been cancelled. Existing accepted orders that already have a transport request retain a completion path for backward compatibility.

This is implementation-only documentation. Formal tests and end-to-end verification remain in the final QA phase.
