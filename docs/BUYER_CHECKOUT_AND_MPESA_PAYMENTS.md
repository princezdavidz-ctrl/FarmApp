# Buyer Marketplace Checkout and M-Pesa Payments

## Scope

This change adds M-Pesa checkout for accepted supplier-product orders. It does not alter farm, driver, veterinary, or supplier subscription billing. It does not reserve or decrement stock; stock remains reserved only when the supplier accepts the purchase request.

## Buyer journey

1. Buyer submits a supplier product request.
2. Supplier accepts it and the existing transactional inventory workflow reserves stock.
3. Buyer opens the accepted order and chooses **Pay with M-Pesa**.
4. Buyer enters a Kenyan phone number and receives an STK push.
5. The backend verifies the callback result against Safaricom's STK query endpoint, validates the amount and receipt, and records the payment.
6. Supplier prepares and packs the order, marks it ready for pickup, then arranges a Driver transport request only after verified payment is recorded.
7. Driver delivery and supplier order completion remain separate status transitions.

## Payment model

- Dedicated `buyer_order_payments` table; no reuse of subscription payment rows.
- Payment records snapshot the order amount and currency.
- M-Pesa is currently enabled only for KES orders and valid Kenyan mobile numbers.
- The M-Pesa gateway uses the configured sandbox or production environment; this code does not change Render credentials or the environment selection.
- Callback settlement updates payment state only. It does not reserve stock, complete the order, or confirm delivery.
- Buyer order history exposes the latest payment state and receipt.

## Safety controls

- Only the buyer who owns an accepted order can initiate checkout or view its payment.
- A row lock on the order serializes concurrent checkout requests and prevents duplicate STK prompts while a payment is pending or initiated.
- Existing pending/initiated attempts are returned rather than creating another charge.
- Ambiguous gateway outcomes remain pending and return HTTP 202 with explicit instructions not to retry. They require reconciliation; no automatic second charge is triggered.
- Callback settlement verifies the callback token, queries Safaricom for the result code, validates the amount and receipt, and locks the payment row before settlement.
- A supplier cannot create a delivery request until the order is marked `ready_for_pickup` and a verified payment is paid.
- Supplier order states progress through `pending`, `accepted`, `preparing`, `ready_for_pickup`, then `completed` after linked delivery completion.
- Buyer receives an in-app notification for verified payment success and callback-confirmed payment failure. Duplicate failure callbacks do not create repeated failure notifications.
- Buyer order history exposes the payment state and a manual refresh action while payment is pending or initiated.
- Payment success does not automatically complete the supplier order; driver delivery completion and supplier closure remain separate.

## Current limitations and follow-up

- Checkout supports M-Pesa/KES only. Card, bank transfer, wallet, cash-on-delivery and non-KES gateways are not enabled.
- Ambiguous STK initiation without a CheckoutRequestID needs a dedicated reconciliation workflow before retry can be safely offered.
- The existing cross-payment-type receipt registry and durable callback event ledger live on a separate FarmApp branch and must be integrated during the final branch-consolidation phase.
- Refunds, partial payments, split payments, chargebacks and automated payment reminders are not implemented.
- The Buyer app refreshes order history to display the latest payment state; dedicated background push notifications for payment outcomes remain follow-up work.

## Deferred final QA

Do not treat this feature as tested. The final test phase must cover:
- KES amount rounding and amount mismatch rejection.
- Invalid phone numbers and non-KES orders.
- Duplicate/concurrent checkout attempts and retry after a confirmed failure.
- Successful, failed, duplicated and delayed callbacks.
- Callback token rejection and STK query failure.
- Buyer ownership and cross-account payment access.
- Delivery dispatch rejection before verified payment and acceptance after payment.
- Regression coverage for all subscription payment types.
- Migration order and PostgreSQL compatibility.

No production migration, live M-Pesa transaction, environment-variable change, deployment, test run or merge was performed as part of this implementation.
