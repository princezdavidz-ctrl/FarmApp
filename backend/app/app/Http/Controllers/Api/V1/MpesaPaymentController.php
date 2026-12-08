<?php

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\MpesaGatewayException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Farm\StoreMpesaPaymentRequest;
use App\Models\DriverPayment;
use App\Models\Farm;
use App\Models\Payment;
use App\Models\SubscriptionPlan;
use App\Models\SupplierPayment;
use App\Models\VeterinaryPayment;
use App\Services\Payments\MpesaService;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use RuntimeException;
use Throwable;

class MpesaPaymentController extends Controller
{
    public function store(StoreMpesaPaymentRequest $request, Farm $farm, MpesaService $mpesa): JsonResponse
    {
        $user = $request->user();
        $membership = $user->farms()->whereKey($farm->id)->first();
        abort_if($membership === null, 403, 'You do not belong to this farm.');
        $isOwner = $user->role === 'farmOwner'
            && ((int) $farm->created_by === (int) $user->id
                || ($membership->pivot->role ?? null) === 'farmOwner');
        abort_unless($isOwner, 403, 'Only the farm owner can initiate subscription payments.');

        $count = (int) ($farm->mother_pig_count ?? 0);
        $plan = SubscriptionPlan::query()->where('code', $request->string('plan'))->where('active', true)->firstOrFail();
        abort_if($count < 1, 422, 'Enter the number of mother pigs before paying.');
        abort_if($plan->pig_limit !== null && $count > $plan->pig_limit, 422, 'This plan does not cover the farm herd size.');
        abort_if(strtoupper($plan->currency) !== 'KES', 422, 'M-Pesa payments require a KES subscription plan.');

        $phone = $request->normalizedPhone() ?? $this->normalizeKenyanPhone($user->phone);
        abort_unless($phone, 422, 'Use a valid Kenyan M-Pesa phone number.');

        $payment = Payment::create([
            'farm_id' => $farm->id,
            'user_id' => $user->id,
            'plan_code' => $plan->code,
            'mother_pig_count' => $count,
            'amount' => $plan->amount,
            'currency' => $plan->currency,
            'duration_days' => max((int) $plan->duration_days, 1),
            'grace_period_days' => max((int) $plan->grace_period_days, 0),
            'phone' => $phone,
            'status' => 'pending',
        ]);

        try {
            $response = $mpesa->initiate($payment);
            $payment->update([
                'merchant_request_id' => $response['MerchantRequestID'] ?? null,
                'checkout_request_id' => $response['CheckoutRequestID'] ?? null,
                'result_description' => $response['CustomerMessage'] ?? null,
            ]);
        } catch (MpesaGatewayException $exception) {
            $payment->update(['status' => 'failed', 'result_description' => 'Unable to start M-Pesa payment.']);

            Log::warning('Safaricom rejected or failed a payment initiation request.', [
                'payment_id' => $payment->id,
                'farm_id' => $farm->id,
                'stage' => $exception->stage,
                'upstream_status' => $exception->upstreamStatus,
                'provider_code' => $exception->providerCode,
                'provider_request_id' => $exception->requestId,
                'provider_message' => $exception->providerMessage,
            ]);

            return response()->json([
                'message' => 'Safaricom could not start the payment. Check that the Daraja environment, shortcode, and credentials belong to the same app.',
                'error' => 'mpesa_upstream_error',
                'provider_code' => $exception->providerCode,
                'reference' => $exception->requestId,
            ], 502);
        } catch (ConnectionException $exception) {
            // A network failure after dispatch does not prove Safaricom rejected the STK push.
            // Keep the record pending so the owner is not encouraged to initiate a duplicate charge.
            $payment->update([
                'status' => 'pending',
                'result_description' => 'Payment request outcome is not yet confirmed. Check M-Pesa messages and contact support before trying again.',
            ]);
            Log::warning('M-Pesa initiation outcome is uncertain; payment retained as pending.', [
                'payment_id' => $payment->id,
                'farm_id' => $farm->id,
                'message' => $exception->getMessage(),
            ]);

            return response()->json([
                'message' => 'The payment request may have reached Safaricom. Check your M-Pesa messages and do not start another payment until this request is reconciled.',
                'error' => 'mpesa_initiation_unconfirmed',
                'payment' => $payment->fresh(),
            ], 202);
        } catch (RuntimeException $exception) {
            // Runtime errors can occur after the provider accepted the request but returned
            // incomplete identifiers. Preserve the payment for manual/provider reconciliation.
            $payment->update([
                'status' => 'pending',
                'result_description' => 'M-Pesa did not return a complete confirmation. Do not retry until this payment is reconciled.',
            ]);
            Log::error('M-Pesa payment configuration or response error.', [
                'payment_id' => $payment->id,
                'farm_id' => $farm->id,
                'message' => $exception->getMessage(),
            ]);

            return response()->json([
                'message' => 'M-Pesa did not return a complete confirmation. Do not start another payment until this request is reconciled.',
                'error' => 'mpesa_initiation_unconfirmed',
                'payment' => $payment->fresh(),
            ], 202);
        } catch (Throwable $exception) {
            // Unknown failures are not proof that a charge was rejected.
            $payment->update([
                'status' => 'pending',
                'result_description' => 'Payment initiation needs reconciliation. Do not submit another payment until support confirms the outcome.',
            ]);
            Log::error('Unexpected M-Pesa initiation failure; payment retained for reconciliation.', [
                'payment_id' => $payment->id,
                'farm_id' => $farm->id,
                'exception' => get_class($exception),
            ]);

            return response()->json([
                'message' => 'Payment initiation could not be confirmed. Do not submit another payment until support reconciles this request.',
                'error' => 'mpesa_initiation_unconfirmed',
                'payment' => $payment->fresh(),
            ], 202);
        }

        return response()->json(['payment' => $payment->fresh()], 201);
    }

    public function callback(Request $request, MpesaService $mpesa): JsonResponse
    {
        $secret = config('services.mpesa.callback_secret');
        abort_unless(
            is_string($secret) && strlen($secret) >= 32 &&
            hash_equals($secret, (string) $request->query('callback_token')),
            403,
            'Invalid payment callback token.',
        );

        $callback = $request->input('Body.stkCallback', []);
        if (! is_array($callback)) {
            return response()->json(['message' => 'Invalid payment callback.'], 422);
        }

        $checkoutId = $callback['CheckoutRequestID'] ?? null;
        $this->recordCallbackEvent('callback_received', 'received', null, null, $checkoutId, null, null, 'Authenticated callback received.');
        $payment = $checkoutId
            ? (Payment::where('checkout_request_id', $checkoutId)->first()
                ?? VeterinaryPayment::where('checkout_request_id', $checkoutId)->first()
                ?? DriverPayment::where('checkout_request_id', $checkoutId)->first()
                ?? SupplierPayment::where('checkout_request_id', $checkoutId)->first())
            : null;

        if (! $payment) {
            $this->recordCallbackEvent('payment_not_found', 'unmatched', null, null, $checkoutId, null, null, 'Callback checkout reference did not match a payment.');
            return response()->json(['ResultCode' => 0, 'ResultDesc' => 'Accepted']);
        }

        if ($payment->status === 'paid') {
            $this->recordCallbackEvent('duplicate_callback', 'already_settled', class_basename($payment), (int) $payment->id, $checkoutId, null, $payment->mpesa_receipt, 'Callback received for an already-paid payment.');
            return response()->json(['ResultCode' => 0, 'ResultDesc' => 'Accepted']);
        }

        try {
            $providerResultCode = $mpesa->queryResultCode($payment);
        } catch (Throwable $exception) {
            $this->recordCallbackEvent('provider_verification_failed', 'retryable_failure', class_basename($payment), (int) $payment->id, $checkoutId, null, null, 'Safaricom verification request failed.');
            Log::warning('Could not verify an M-Pesa callback with Safaricom.', [
                'payment_id' => $payment->id,
                'payment_type' => class_basename($payment),
                'farm_id' => $payment instanceof Payment ? $payment->farm_id : null,
                'message' => $exception->getMessage(),
            ]);

            return response()->json(['message' => 'Payment verification is temporarily unavailable.'], 503);
        }

        $resultCode = filter_var($callback['ResultCode'] ?? null, FILTER_VALIDATE_INT);
        if ($resultCode === false || $resultCode !== $providerResultCode) {
            $this->recordCallbackEvent('verification_mismatch', 'rejected', class_basename($payment), (int) $payment->id, $checkoutId, is_int($resultCode) ? $resultCode : null, null, 'Callback result did not match provider verification.');
            Log::warning('Rejected an M-Pesa callback that did not match provider verification.', [
                'payment_id' => $payment->id,
                'payment_type' => class_basename($payment),
                'farm_id' => $payment instanceof Payment ? $payment->farm_id : null,
            ]);

            return response()->json(['message' => 'Payment callback could not be verified.'], 422);
        }

        $metadata = collect($callback['CallbackMetadata']['Item'] ?? [])
            ->filter(fn ($item): bool => is_array($item) && isset($item['Name']))
            ->keyBy('Name');
        $receipt = data_get($metadata->get('MpesaReceiptNumber'), 'Value');
        if ($resultCode === 0 &&
            ((int) data_get($metadata->get('Amount'), 'Value', -1) !== (int) ceil((float) $payment->amount) ||
                blank($receipt))) {
            $this->recordCallbackEvent('success_metadata_invalid', 'rejected', class_basename($payment), (int) $payment->id, $checkoutId, $resultCode, is_string($receipt) ? $receipt : null, 'Verified success callback lacked a matching amount or receipt.');
            Log::warning('Rejected an incomplete or mismatched successful M-Pesa callback.', [
                'payment_id' => $payment->id,
                'payment_type' => class_basename($payment),
                'farm_id' => $payment instanceof Payment ? $payment->farm_id : null,
            ]);

            return response()->json(['message' => 'Payment callback could not be verified.'], 422);
        }

        $deferredEvent = null;
        DB::transaction(function () use ($payment, $callback, $resultCode, $receipt, &$deferredEvent): void {
            $lockedPayment = $payment::query()->lockForUpdate()->find($payment->id);
            if ($lockedPayment === null) {
                return;
            }
            if ($lockedPayment->status === 'paid') {
                $deferredEvent = ['duplicate_callback', 'already_settled', class_basename($lockedPayment), (int) $lockedPayment->id, $lockedPayment->checkout_request_id, null, $lockedPayment->mpesa_receipt, 'Concurrent callback found an already-paid payment.'];
                return;
            }

            if ($resultCode !== 0) {
                $lockedPayment->update([
                    'status' => 'failed',
                    'result_description' => $callback['ResultDesc'] ?? 'Payment failed.',
                ]);
                $deferredEvent = ['provider_declined', 'settled_failed', class_basename($lockedPayment), (int) $lockedPayment->id, $lockedPayment->checkout_request_id, $resultCode, null, 'Safaricom verified a non-success result.'];

                return;
            }

            // Safaricom receipts are global transaction identifiers. The individual
            // payment tables have their own unique indexes, so also guard against a
            // receipt being attached to a different Agricore product payment.
            $paymentModels = [
                Payment::class,
                VeterinaryPayment::class,
                DriverPayment::class,
                SupplierPayment::class,
            ];

            $receiptAlreadyUsed = collect($paymentModels)->contains(
                fn (string $model): bool => $model::query()
                    ->where('mpesa_receipt', $receipt)
                    ->when($model === $payment::class, fn ($query) => $query->where('id', '!=', $lockedPayment->id))
                    ->exists()
            );

            if ($receiptAlreadyUsed) {
                $lockedPayment->update([
                    'status' => 'pending',
                    'result_description' => 'Safaricom receipt reference is already associated with another Agricore payment. Support reconciliation is required.',
                ]);
                $deferredEvent = ['receipt_collision', 'manual_review', class_basename($lockedPayment), (int) $lockedPayment->id, $lockedPayment->checkout_request_id, $resultCode, $receipt, 'Receipt already belongs to another payment.'];
                Log::critical('M-Pesa receipt collision detected across Agricore payment types.', [
                    'payment_id' => $lockedPayment->id,
                    'payment_type' => class_basename($lockedPayment),
                    'receipt' => $receipt,
                ]);

                return;
            }

            // The unique receipt registry closes the race where two different
            // payment types receive the same Safaricom receipt concurrently.
            $receiptClaimed = DB::table('mpesa_callback_receipts')->insertOrIgnore([
                'receipt' => $receipt,
                'payment_type' => class_basename($lockedPayment),
                'payment_id' => $lockedPayment->id,
                'created_at' => now(),
                'updated_at' => now(),
            ]);

            if ($receiptClaimed !== 1) {
                $lockedPayment->update([
                    'status' => 'pending',
                    'result_description' => 'Safaricom receipt reference has already been claimed by another payment. Support reconciliation is required.',
                ]);
                $deferredEvent = ['receipt_claim_conflict', 'manual_review', class_basename($lockedPayment), (int) $lockedPayment->id, $lockedPayment->checkout_request_id, $resultCode, $receipt, 'Unique receipt registry rejected a duplicate claim.'];
                Log::critical('Concurrent M-Pesa receipt claim rejected.', [
                    'payment_id' => $lockedPayment->id,
                    'payment_type' => class_basename($lockedPayment),
                    'receipt' => $receipt,
                ]);

                return;
            }

            $lockedPayment->update([
                'status' => 'paid',
                'mpesa_receipt' => $receipt,
                'result_description' => $callback['ResultDesc'] ?? 'Payment received.',
                'paid_at' => now(),
            ]);
            $deferredEvent = ['payment_settled', 'paid', class_basename($lockedPayment), (int) $lockedPayment->id, $lockedPayment->checkout_request_id, $resultCode, $receipt, 'Safaricom callback verified and payment settled.'];
            if ($lockedPayment instanceof DriverPayment) {
                $profile = $lockedPayment->driverProfile;
                $now = now();
                $base = $profile->subscription_expires_at?->isFuture()
                    ? $profile->subscription_expires_at->copy()
                    : $now;
                $profile->update([
                    'subscription_paid_at' => $now,
                    'subscription_expires_at' => $base->addDays(max($lockedPayment->duration_days, 1)),
                ]);
            } elseif ($lockedPayment instanceof VeterinaryPayment) {
                $profile = $lockedPayment->veterinarianProfile;
                $now = now();
                $base = $profile->subscription_expires_at?->isFuture()
                    ? $profile->subscription_expires_at->copy()
                    : $now;
                $profile->update([
                    'subscription_paid_at' => $now,
                    'subscription_expires_at' => $base->addDays(max($lockedPayment->duration_days, 1)),
                ]);
            } elseif ($lockedPayment instanceof SupplierPayment) {
                $profile = $lockedPayment->supplierProfile;
                $now = now();
                $base = $profile->subscription_expires_at?->isFuture()
                    ? $profile->subscription_expires_at->copy()
                    : $now;
                $profile->update([
                    'subscription_paid_at' => $now,
                    'subscription_expires_at' => $base->addDays(max($lockedPayment->duration_days, 1)),
                ]);
            } else {
                $farm = $lockedPayment->farm()->lockForUpdate()->first();
                $plan = SubscriptionPlan::query()->where('code', $lockedPayment->plan_code)->first();

                if ($farm !== null) {
                    $now = now();
                    $paidAt = $lockedPayment->paid_at ?? $now;
                    $currentExpiry = $farm->subscription_expires_at;
                    $stillRenewable = $currentExpiry !== null && (
                        $currentExpiry->isFuture()
                        || ($farm->subscription_grace_ends_at?->isFuture() ?? false)
                    );
                    $base = $stillRenewable ? $currentExpiry->copy() : $paidAt->copy();
                    $startedAt = $stillRenewable
                        ? ($farm->subscription_started_at ?? $paidAt)
                        : $paidAt;
                    // New payments carry immutable term snapshots. Legacy payment rows fall back
                    // to the plan catalogue because those columns were added later.
                    $durationDays = max((int) ($lockedPayment->duration_days ?? $plan?->duration_days ?? 30), 1);
                    $graceDays = max((int) ($lockedPayment->grace_period_days ?? $plan?->grace_period_days ?? 7), 0);
                    $expiresAt = $base->addDays($durationDays);

                    $farm->update([
                        'subscription_plan' => $lockedPayment->plan_code,
                        'subscription_started_at' => $startedAt,
                        'subscription_expires_at' => $expiresAt,
                        'subscription_grace_ends_at' => $expiresAt->copy()->addDays($graceDays),
                    ]);
                }
            }
        });

        if ($deferredEvent !== null) {
            $this->recordCallbackEvent(...$deferredEvent);
        }

        return response()->json(['ResultCode' => 0, 'ResultDesc' => 'Accepted']);
    }


    /**
     * Persist callback lifecycle metadata without storing the raw provider payload,
     * callback token, payer credentials, or unfiltered provider messages.
     */
    private function recordCallbackEvent(
        string $eventType,
        string $outcome,
        ?string $paymentType,
        ?int $paymentId,
        ?string $checkoutRequestId,
        ?int $providerResultCode,
        ?string $receipt,
        string $message,
    ): void {
        try {
            DB::table('mpesa_callback_events')->insert([
                'event_type' => $eventType,
                'outcome' => $outcome,
                'payment_type' => $paymentType,
                'payment_id' => $paymentId,
                'checkout_request_id' => $checkoutRequestId,
                'provider_result_code' => $providerResultCode,
                'receipt_reference' => $receipt,
                'message' => $message,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        } catch (Throwable $exception) {
            Log::error('Could not persist M-Pesa callback event.', [
                'event_type' => $eventType,
                'payment_type' => $paymentType,
                'payment_id' => $paymentId,
                'exception' => get_class($exception),
            ]);
        }
    }

    private function normalizeKenyanPhone(string $phone): ?string
    {
        $normalized = preg_replace('/\D+/', '', $phone);
        if (str_starts_with($normalized, '0')) {
            $normalized = '254'.substr($normalized, 1);
        }

        return preg_match('/^254[17]\d{8}$/', $normalized) ? $normalized : null;
    }
}
