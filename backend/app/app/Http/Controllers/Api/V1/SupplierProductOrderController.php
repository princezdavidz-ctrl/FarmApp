<?php

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\MpesaGatewayException;
use App\Http\Controllers\Controller;
use App\Models\Buyer;
use App\Models\BuyerOrderPayment;
use App\Models\BuyerNotification;
use App\Models\SupplierProduct;
use App\Models\SupplierProductOrder;
use App\Models\SupplierProfile;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;
use Throwable;

class SupplierProductOrderController extends Controller
{
    public function buyerOrders(Request $request): JsonResponse
    {
        abort_unless($request->user()?->role === 'buyer', 403, 'Only buyer accounts can view these orders.');
        $buyer = $request->user()->buyer()->firstOrCreate([]);
        $orders = SupplierProductOrder::query()
            ->where('buyer_id', $buyer->id)
            ->with(['product', 'supplierProfile:id,business_name,county', 'transportRequest.driver.user:id,name,phone'])
            ->latest()
            ->limit(200)
            ->get();

        return response()->json(['data' => $orders->map(fn (SupplierProductOrder $order) => $this->orderData($order))]);
    }

    public function store(Request $request, SupplierProduct $product): JsonResponse
    {
        abort_unless($request->user()?->role === 'buyer', 403, 'Only buyer accounts can place supplier product requests.');
        $data = $request->validate([
            'quantity' => ['required', 'integer', 'min:1', 'max:100000'],
            'message' => ['nullable', 'string', 'max:2000'],
        ]);
        $buyer = $request->user()->buyer()->firstOrCreate([]);

        $order = DB::transaction(function () use ($product, $buyer, $data): SupplierProductOrder {
            $lockedProduct = SupplierProduct::query()->whereKey($product->id)->lockForUpdate()->firstOrFail();
            $profile = SupplierProfile::query()->whereKey($lockedProduct->supplier_profile_id)->firstOrFail();
            abort_unless(
                $lockedProduct->active && $profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(),
                404,
                'This supplier product is no longer available.',
            );
            abort_unless(
                $lockedProduct->stock_quantity >= $data['quantity'],
                422,
                'The requested quantity is greater than the supplier stock currently available.',
            );

            return SupplierProductOrder::query()->create([
                'supplier_profile_id' => $profile->id,
                'supplier_product_id' => $lockedProduct->id,
                'buyer_id' => $buyer->id,
                'quantity' => $data['quantity'],
                'unit_price' => $lockedProduct->price,
                'currency' => $lockedProduct->currency,
                'unit' => $lockedProduct->unit,
                'status' => 'pending',
                'message' => $data['message'] ?? null,
            ]);
        });

        return response()->json([
            'data' => $this->orderData($order->fresh()->load(['product', 'supplierProfile:id,business_name,county'])),
            'message' => 'Your purchase request has been sent to the supplier. Stock is not reserved until the supplier accepts.',
        ], 201);
    }

    public function cancelBuyerOrder(Request $request, SupplierProductOrder $order): JsonResponse
    {
        abort_unless($request->user()?->role === 'buyer', 403);
        $buyer = $request->user()->buyer()->firstOrCreate([]);
        abort_unless((int) $order->buyer_id === (int) $buyer->id, 404);

        $updated = DB::transaction(function () use ($order): SupplierProductOrder {
            $locked = SupplierProductOrder::query()->whereKey($order->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'pending', 409, 'Only requests awaiting supplier acceptance can be cancelled.');
            $locked->update(['status' => 'cancelled', 'cancelled_at' => now()]);
            return $locked->fresh();
        });

        return response()->json(['data' => $this->orderData($updated->load(['product', 'supplierProfile:id,business_name,county']))]);
    }

    public function supplierOrders(Request $request): JsonResponse
    {
        $profile = $this->supplierProfileFor($request);
        $orders = SupplierProductOrder::query()
            ->where('supplier_profile_id', $profile->id)
            ->with(['product', 'buyer.user:id,name,email,phone', 'transportRequest.driver.user:id,name,phone'])
            ->latest()
            ->limit(200)
            ->get();

        return response()->json(['data' => $orders->map(fn (SupplierProductOrder $order) => $this->orderData($order))]);
    }

    public function updateSupplierOrderStatus(Request $request, SupplierProductOrder $order): JsonResponse
    {
        $profile = $this->supplierProfileFor($request);
        abort_unless((int) $order->supplier_profile_id === (int) $profile->id, 404);
        $data = $request->validate([
            'status' => ['required', Rule::in(['accepted', 'rejected', 'preparing', 'ready_for_pickup', 'completed', 'cancelled'])],
        ]);

        $previousStatus = $order->status;
        $updated = DB::transaction(function () use ($order, $profile, $data): SupplierProductOrder {
            $lockedOrder = SupplierProductOrder::query()->whereKey($order->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $lockedOrder->supplier_profile_id === (int) $profile->id, 404);
            $lockedProduct = SupplierProduct::query()->whereKey($lockedOrder->supplier_product_id)->lockForUpdate()->firstOrFail();
            $previous = $lockedOrder->status;
            $next = $data['status'];
            $linkedTransport = $lockedOrder->transportRequest()->first();

            if ($next === 'completed') {
                abort_unless($linkedTransport !== null && $linkedTransport->status === 'completed', 409, 'The linked driver delivery must be completed before closing this supplier order.');
            }
            if (in_array($previous, ['accepted', 'preparing', 'ready_for_pickup'], true) && $next === 'cancelled') {
                abort_unless(! $lockedOrder->payments()->where('status', 'paid')->exists(), 409, 'This order has a verified payment. A refund workflow is required before cancellation.');
            }
            if ($next === 'cancelled' && $linkedTransport !== null) {
                abort_unless($linkedTransport->status === 'cancelled', 409, 'Cancel the linked transport request before cancelling this accepted order.');
            }

            if ($previous === $next) {
                return $lockedOrder->fresh();
            }

            $allowed = match ($previous) {
                'pending' => ['accepted', 'rejected'],
                'accepted' => ['preparing', 'cancelled'],
                'preparing' => ['ready_for_pickup', 'cancelled'],
                'ready_for_pickup' => ['completed', 'cancelled'],
                default => [],
            };
            abort_unless(in_array($next, $allowed, true), 409, 'This order has already reached a final status or the requested transition is not allowed.');

            if ($next === 'accepted') {
                abort_unless(
                    $lockedProduct->active && $lockedProduct->stock_quantity >= $lockedOrder->quantity,
                    409,
                    'There is not enough available stock to accept this order.',
                );
                $lockedProduct->decrement('stock_quantity', $lockedOrder->quantity);
                $lockedOrder->update(['status' => 'accepted', 'accepted_at' => now()]);
            } elseif (in_array($previous, ['accepted', 'preparing', 'ready_for_pickup'], true) && $next === 'cancelled') {
                $lockedProduct->increment('stock_quantity', $lockedOrder->quantity);
                $lockedOrder->update(['status' => 'cancelled', 'cancelled_at' => now()]);
            } elseif ($next === 'completed') {
                $lockedOrder->update(['status' => 'completed', 'completed_at' => now()]);
            } else {
                $lockedOrder->update(['status' => 'rejected']);
            }

            return $lockedOrder->fresh();
        });

        if ($previousStatus !== $updated->status) {
            $buyerUserId = $updated->buyer()->value('user_id');
            if ($buyerUserId !== null) {
                [$type, $title, $body] = match ($updated->status) {
                    'accepted' => ['supplier_order_accepted', 'Supplier accepted your request', 'Your requested quantity has been reserved. The supplier will prepare your order.'],
                    'preparing' => ['supplier_order_preparing', 'Supplier is preparing your order', 'The supplier has started preparing and packing your order.'],
                    'ready_for_pickup' => ['supplier_order_ready_for_pickup', 'Order ready for pickup', 'Your order has been packed and is ready for driver collection.'],
                    'rejected' => ['supplier_order_rejected', 'Supplier declined your request', 'The supplier could not fulfil this purchase request. No stock was reserved.'],
                    'cancelled' => ['supplier_order_cancelled', 'Supplier order cancelled', 'The supplier cancelled this order and released its reserved stock.'],
                    'completed' => ['supplier_order_completed', 'Supplier order completed', 'Your supplier order and its linked delivery have been completed.'],
                    default => ['supplier_order_update', 'Supplier order updated', 'Your supplier order status has changed.'],
                };
                BuyerNotification::create([
                    'buyer_user_id' => $buyerUserId,
                    'type' => $type,
                    'title' => $title,
                    'body' => $body,
                    'action_route' => '/buyer/orders',
                ]);
            }
        }

        return response()->json(['data' => $this->orderData($updated->load(['product', 'supplierProfile:id,business_name,county']))]);
    }

    public function pay(Request $request, SupplierProductOrder $order, MpesaService $mpesa): JsonResponse
    {
        abort_unless($request->user()?->role === 'buyer', 403, 'Only buyer accounts can pay for marketplace orders.');
        $buyer = $request->user()->buyer()->firstOrCreate([]);
        abort_unless((int) $order->buyer_id === (int) $buyer->id, 404);
        abort_unless($order->status === 'accepted', 409, 'The supplier must accept the order before payment.');
        abort_unless(strtoupper($order->currency) === 'KES', 422, 'M-Pesa checkout currently supports KES orders only.');
        $data = $request->validate(['phone' => ['required', 'string', 'max:30']]);
        $phone = $this->normalizeKenyanPhone($data['phone']);
        abort_unless($phone !== null, 422, 'Enter a valid Kenyan M-Pesa phone number.');

        [$payment, $existingAttempt] = DB::transaction(function () use ($order, $buyer, $request, $phone): array {
            $lockedOrder = SupplierProductOrder::query()->whereKey($order->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $lockedOrder->buyer_id === (int) $buyer->id, 404);
            abort_unless($lockedOrder->status === 'accepted', 409, 'The supplier must accept the order before payment.');

            $existing = BuyerOrderPayment::query()
                ->where('supplier_product_order_id', $lockedOrder->id)
                ->whereIn('status', ['pending', 'initiated'])
                ->lockForUpdate()
                ->latest()
                ->first();
            if ($existing !== null) {
                return [$existing, true];
            }

            $created = BuyerOrderPayment::query()->create([
                'supplier_product_order_id' => $lockedOrder->id,
                'buyer_user_id' => $request->user()->id,
                'amount' => $lockedOrder->unit_price * $lockedOrder->quantity,
                'currency' => $lockedOrder->currency,
                'phone' => $phone,
                'status' => 'pending',
            ]);
            return [$created, false];
        });

        if ($existingAttempt) {
            return response()->json([
                'payment' => $this->paymentData($payment),
                'message' => 'A payment attempt is already pending. Check its status before trying again.',
            ], 202);
        }

        try {
            $response = $mpesa->initiate($payment);
            $payment->update([
                'merchant_request_id' => $response['MerchantRequestID'] ?? null,
                'checkout_request_id' => $response['CheckoutRequestID'] ?? null,
                'result_description' => $response['CustomerMessage'] ?? 'STK push sent.',
                'status' => 'initiated',
            ]);
        } catch (MpesaGatewayException $exception) {
            if ($exception->upstreamStatus !== null && $exception->upstreamStatus < 500) {
                $payment->update(['status' => 'failed', 'result_description' => 'Safaricom rejected the payment request.']);
                return response()->json([
                    'payment' => $this->paymentData($payment->fresh()),
                    'message' => 'Safaricom rejected the payment request. You can review the details and try again.',
                ], 502);
            }
            Log::warning('Buyer marketplace M-Pesa gateway outcome is uncertain.', ['buyer_order_payment_id' => $payment->id]);
            return response()->json([
                'payment' => $this->paymentData($payment),
                'message' => 'Payment initiation could not be confirmed. Do not retry yet; check payment status first.',
            ], 202);
        } catch (ConnectionException $exception) {
            Log::warning('Buyer marketplace M-Pesa initiation outcome is uncertain.', ['buyer_order_payment_id' => $payment->id]);
            return response()->json([
                'payment' => $this->paymentData($payment),
                'message' => 'Payment initiation could not be confirmed. Do not retry yet; check payment status first.',
            ], 202);
        } catch (Throwable $exception) {
            Log::warning('Buyer marketplace M-Pesa initiation outcome requires reconciliation.', [
                'buyer_order_payment_id' => $payment->id,
                'exception' => class_basename($exception),
            ]);
            return response()->json([
                'payment' => $this->paymentData($payment),
                'message' => 'Payment initiation is not confirmed. Do not retry yet; check payment status first.',
            ], 202);
        }

        return response()->json(['payment' => $this->paymentData($payment->fresh())], 201);
    }

    public function paymentStatus(Request $request, BuyerOrderPayment $payment): JsonResponse
    {
        abort_unless($request->user()?->role === 'buyer' && (int) $payment->buyer_user_id === (int) $request->user()->id, 404);
        return response()->json(['payment' => $this->paymentData($payment)]);
    }

    private function paymentData(BuyerOrderPayment $payment): array
    {
        return [
            'id' => (string) $payment->id,
            'order_id' => (string) $payment->supplier_product_order_id,
            'amount' => (float) $payment->amount,
            'currency' => $payment->currency,
            'status' => $payment->status,
            'receipt' => $payment->mpesa_receipt,
            'message' => $payment->result_description,
            'paid_at' => $payment->paid_at?->toIso8601String(),
        ];
    }

    private function normalizeKenyanPhone(string $phone): ?string
    {
        $normalized = preg_replace('/\\D+/', '', $phone);
        if (str_starts_with($normalized, '0')) $normalized = '254'.substr($normalized, 1);
        if (str_starts_with($normalized, '7') || str_starts_with($normalized, '1')) $normalized = '254'.$normalized;
        return preg_match('/^254[17]\\d{8}$/', $normalized) ? $normalized : null;
    }

    private function supplierProfileFor(Request $request): SupplierProfile
    {
        abort_unless($request->user()?->role === 'animalSupplier', 403, 'Only supplier accounts can manage supplier product orders.');
        $profile = $request->user()->supplierProfile()->firstOrFail();
        abort_unless(
            $profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(),
            403,
            'An approved supplier account with an active subscription is required.',
        );

        return $profile;
    }

    private function orderData(SupplierProductOrder $order): array
    {
        $latestPayment = $order->payments()->latest()->first();

        return [
            'id' => (string) $order->id,
            'quantity' => $order->quantity,
            'unit_price' => (float) $order->unit_price,
            'currency' => $order->currency,
            'unit' => $order->unit,
            'total' => round((float) $order->unit_price * $order->quantity, 2),
            'status' => $order->status,
            'payment' => $latestPayment === null ? null : $this->paymentData($latestPayment),
            'message' => $order->message,
            'accepted_at' => $order->accepted_at?->toIso8601String(),
            'completed_at' => $order->completed_at?->toIso8601String(),
            'cancelled_at' => $order->cancelled_at?->toIso8601String(),
            'created_at' => $order->created_at?->toIso8601String(),
            'product' => $order->product === null ? null : [
                'id' => (string) $order->product->id,
                'name' => $order->product->name,
                'category' => $order->product->category,
                'active' => $order->product->active,
                'current_stock' => $order->product->stock_quantity,
            ],
            'supplier' => $order->supplierProfile === null ? null : [
                'name' => $order->supplierProfile->business_name,
                'county' => $order->supplierProfile->county,
            ],
            'buyer' => $order->relationLoaded('buyer') && $order->buyer !== null ? [
                'name' => $order->buyer->user?->name,
                'email' => $order->buyer->user?->email,
                'phone' => $order->buyer->user?->phone,
            ] : null,
            'transport' => $order->relationLoaded('transportRequest') && $order->transportRequest !== null
                ? [
                    'id' => (string) $order->transportRequest->id,
                    'status' => $order->transportRequest->status,
                    'service_type' => $order->transportRequest->service_type,
                    'vehicle_type' => $order->transportRequest->vehicle_type,
                    'pickup_address' => $order->transportRequest->pickup_address,
                    'destination_address' => $order->transportRequest->destination_address,
                    'arrived_at' => $order->transportRequest->arrived_at?->toIso8601String(),
                    'completed_at' => $order->transportRequest->completed_at?->toIso8601String(),
                    'delivery_confirmation' => $order->transportRequest->delivery_confirmation,
                    'driver_name' => $order->transportRequest->driver?->user?->name,
                    'driver_phone' => $order->transportRequest->driver?->user?->phone,
                    'driver_latitude' => in_array($order->transportRequest->status, ['accepted', 'in_transit'], true)
                        && $order->transportRequest->driver?->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(5))
                            ? $order->transportRequest->driver?->latitude
                            : null,
                    'driver_longitude' => in_array($order->transportRequest->status, ['accepted', 'in_transit'], true)
                        && $order->transportRequest->driver?->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(5))
                            ? $order->transportRequest->driver?->longitude
                            : null,
                ]
                : null,
        ];
    }
}
