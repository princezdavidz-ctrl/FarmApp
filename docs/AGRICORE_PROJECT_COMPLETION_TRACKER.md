# Agricore project completion tracker

Last updated: 2026-12-09

## Working rules

- Implement in feature branches; do not merge until the final phase.
- Commit each completed implementation task and update this tracker.
- Formal automated testing, branch synchronization, conflict resolution, and merging are reserved for the final phase.
- Do not describe code as runtime-verified until tests have run.
- Do not deploy, run production migrations, or change production configuration without explicit approval.
- A task is marked **implemented and committed** when its code and documentation are committed. QA status remains separate.

## Project scope

1. Farmer application
2. Buyer marketplace application
3. Supplier application
4. Veterinary application
5. Driver application
6. Agricore CRM
7. Agricore Local Grocery application (new, geographically restricted)
8. Shared backend, infrastructure, security, and cross-application integrations

## Completed implementation already committed (not yet merged/tested)

### Buyer / Supplier / Driver order foundation

Branch: `feature/agricore-supplier-order-delivery`

Compared with `main` on 2026-12-09: 42 commits ahead, 0 behind. The branch includes committed changes to Buyer, Supplier, backend order/transport APIs, database migrations, and documentation.

- [x] Buyer supplier-product purchase requests and order history.
- [x] Buyer order status visibility and pending-order cancellation.
- [x] Supplier incoming buyer-order queue.
- [x] Supplier accept/reject workflow.
- [x] Transactional stock reservation on supplier acceptance.
- [x] Transactional stock restoration when an accepted order is cancelled.
- [x] Price/quantity snapshots for supplier orders.
- [x] Link accepted supplier orders to the existing Driver transport workflow.
- [x] Buyer delivery status, driver contact, and delivery confirmation visibility.
- [x] Buyer notifications for supplier and delivery status changes.
- [x] Supplier order cannot be completed before linked delivery completion.
- [x] Document the lifecycle and final QA requirements.

Status: **implementation committed; not tested, not merged, not deployed**.

Remaining in this workstream:
- [x] Explicit preparation and packing state (`preparing`).
- [x] Ready-for-pickup handoff state and Supplier UI.
- [x] Require ready-for-pickup before creating a new linked Driver delivery.
- [ ] Confirm stock edge cases, concurrent orders, cancellation, and failed delivery handling during final QA.
- [ ] Verify Buyer, Supplier, and Driver screens together during final QA.

### Supplier stock visibility

- [x] Low-stock and out-of-stock indicators.
- [x] Dashboard and product-list warnings.
- [x] Supplier stock guidance documentation.

Status: **implementation committed on its feature branch; not tested, not merged, not deployed**.

## Remaining implementation roadmap

Estimates are remaining focused engineering effort, not calendar guarantees. Existing committed code is accounted for; avoid rebuilding it.

| Workstream | Remaining estimate | Status |
|---|---:|---|
| Supplier fulfilment finishing work | 0 working days of planned feature coding | Implemented; QA deferred |
| Buyer–Supplier–Driver integration finishing work | 2–4 working days | In progress |
| Veterinary application | 4–6 working days | Pending |
| Farmer application | 3–5 working days | Partially implemented |
| Agricore CRM | 3–5 working days | Partially implemented |
| Cross-application integration and notifications | 4–6 working days | Pending |
| Local Grocery application | 10–15 working days | New |
| Infrastructure and deployment readiness | 4–6 working days | Partially implemented |
| Final testing, conflict resolution, merging | 5–10 working days | Reserved for final phase |

Planning allowance after accounting for overlapping work and shared components:
- Remaining implementation: approximately **5.5–8.5 weeks** after the supplier workflow implementation completed on 2026-12-09.
- Final QA, branch synchronization, merging, and deployment preparation: approximately **1–2 additional weeks**.
- Overall remaining target: approximately **6.5–10.5 weeks**.

Recalculate this estimate after each committed task. Deduct only the effort genuinely eliminated by the completed task; do not deduct deferred QA work.

## Local Grocery application — new scope

The Grocery application is a separate customer/store experience using shared Agricore identity, backend capabilities, payments, notifications, and CRM administration where practical.

### Customer application
- [ ] Account registration and sign-in.
- [ ] Delivery address and map pin.
- [ ] Browse eligible nearby stores.
- [ ] Product catalogue, search, categories, and stock visibility.
- [ ] Cart and checkout.
- [ ] Delivery or store collection.
- [ ] Payment status, order history, tracking, and notifications.
- [ ] Cancellation, substitution, and refund request flows.

### Store dashboard
- [ ] Store onboarding, verification, and profile.
- [ ] Store coordinates and service-area configuration.
- [ ] Opening hours and temporary closure.
- [ ] Product catalogue, pricing, images, and inventory.
- [ ] Accept/reject and prepare orders.
- [ ] Out-of-stock substitution workflow.
- [ ] Sales, stock, and order reporting.
- [ ] Staff access and permissions.

### Geographic eligibility engine
- [ ] Store point coordinates.
- [ ] Configurable delivery radius and/or service polygon.
- [ ] Customer coordinate validation at browse and checkout.
- [ ] Server-side eligibility enforcement (not just a client-side map check).
- [ ] Delivery fee and minimum-order rules by service area.
- [ ] Prevent checkout when the address is outside the selected store's coverage.
- [ ] Prevent orders when a store is closed or cannot fulfil the basket.
- [ ] Record the delivery address and service-area decision on the order for auditability.

Initial launch area and store operating model remain to be confirmed. Keep geographic areas configurable so the system can start with one locality and expand without redesign.

### Delivery and CRM
- [ ] Integrate grocery delivery with the existing Driver workflow where the data model permits.
- [ ] Store/driver handoff, proof of delivery, and failed-delivery handling.
- [ ] CRM store approvals and account controls.
- [ ] CRM service-area management and order monitoring.
- [ ] Commission, fee, refund, and performance reporting.

## Final phase — do not start until implementation is complete

- [ ] Synchronize feature branches with the final base branch.
- [ ] Resolve conflicts and review combined migrations.
- [ ] Backend feature/integration tests.
- [ ] Flutter build/analyzer/tests for each mobile app.
- [ ] CRM build and integration checks.
- [ ] Cross-app Buyer → Supplier → Driver delivery scenarios.
- [ ] Grocery geographic boundary, checkout, stock, payment, and refund scenarios.
- [ ] Authorization, privacy, tenant isolation, and abuse/security checks.
- [ ] Resolve all critical/high-severity findings.
- [ ] Merge approved branches.
- [ ] Prepare deployment, backup, rollback, and post-deployment verification.
- [ ] Deploy only after explicit authorization.

## Update log

### 2026-12-09
- Verified the Supplier/Buyer/Driver order-delivery branch is 42 commits ahead of main and 0 behind.
- Marked the committed supplier order, stock reservation, buyer history, and linked delivery foundation as implemented.
- Kept formal testing, merging, and deployment explicitly pending.
- Added supplier preparation and ready-for-pickup states, buyer notifications, supplier UI actions, and a backend dispatch gate; committed in this branch.
- Removed approximately 1–3 working days of remaining supplier fulfilment feature coding. Remaining implementation estimate is now approximately **5.5–8.5 weeks** (shared integration work remains); final QA/merge remains **1–2 weeks**.
