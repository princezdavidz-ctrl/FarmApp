# Supplier stock visibility

The Supplier app now surfaces product availability using the existing `stock_quantity`
field returned by the supplier product API.

## Current behavior

- A product with zero or negative available quantity is classified as out of stock.
- A product with 1–5 units is classified as low stock.
- Products with more than 5 units are treated as adequately stocked.
- The Supplier dashboard shows total low-stock and out-of-stock product counts.
- The dashboard and Products page show a stock attention notice when any product needs review.
- Product tiles display a clear low-stock or out-of-stock message.
- Out-of-stock listings remain supplier-controlled; the app advises the supplier to switch the listing off until replenished rather than silently changing listing state.

## Scope and limitations

- The low-stock threshold is currently a fixed five units and is not configurable.
- Stock values are read from the existing product API; this change adds no database migration or new backend endpoint.
- This is supplier-side visibility only. It does not reserve stock, decrement stock after an order, or guarantee marketplace availability during concurrent purchases.
- Offline demo product records are supported through their existing `stock` field.
- Tests, merge, and production deployment remain deferred to the final project phase.

## Follow-up work

- Decide whether thresholds should be configurable per product or category.
- Connect confirmed Buyer orders to stock reservation/decrement with transactional safeguards.
- Add stock movement history and restock records if supplier operations require an audit trail.
- Confirm how cancelled/refunded orders should release reserved stock.
