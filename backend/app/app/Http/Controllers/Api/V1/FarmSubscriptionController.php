<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Farm\UpdateSubscriptionRequest;
use App\Http\Resources\FarmResource;
use App\Models\Farm;
use App\Models\Payment;
use App\Models\SubscriptionPlan;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class FarmSubscriptionController extends Controller
{
    public function payments(Request $request, Farm $farm): JsonResponse
    {
        $user = $request->user();
        $isOwner = $this->isFarmOwner($user, $farm);

        if (! $isOwner) {
            abort(403, 'Only the farm owner can view billing history.');
        }

        $payments = Payment::query()
            ->where('farm_id', $farm->id)
            ->latest()
            ->limit(50)
            ->get()
            ->map(fn (Payment $payment): array => [
                'id' => (string) $payment->id,
                'plan_code' => $payment->plan_code,
                'duration_days' => $payment->duration_days,
                'grace_period_days' => $payment->grace_period_days,
                'amount' => $payment->amount,
                'currency' => $payment->currency,
                'status' => $payment->status,
                'receipt' => $payment->mpesa_receipt,
                'description' => $payment->result_description,
                'created_at' => $payment->created_at,
                'paid_at' => $payment->paid_at,
            ]);

        return response()->json(['data' => $payments]);
    }

    public function payment(Request $request, Farm $farm, Payment $payment): JsonResponse
    {
        abort_unless((int) $payment->farm_id === (int) $farm->id, 404);

        $user = $request->user();
        $isOwner = $this->isFarmOwner($user, $farm);
        $isInitiator = (int) $payment->user_id === (int) $user->id;

        abort_unless($isOwner || $isInitiator, 403, 'You cannot view this payment.');

        return response()->json([
            'payment' => [
                'id' => (string) $payment->id,
                'plan_code' => $payment->plan_code,
                'duration_days' => $payment->duration_days,
                'grace_period_days' => $payment->grace_period_days,
                'amount' => $payment->amount,
                'currency' => $payment->currency,
                'status' => $payment->status,
                'receipt' => $payment->mpesa_receipt,
                'description' => $payment->result_description,
                'created_at' => $payment->created_at,
                'paid_at' => $payment->paid_at,
            ],
        ]);
    }

    public function update(UpdateSubscriptionRequest $request, Farm $farm): JsonResponse
    {
        $user = $request->user();
        abort_unless($this->isFarmOwner($user, $farm), 403, 'Only the farm owner can choose a subscription.');

        $plan = SubscriptionPlan::query()
            ->where('code', $request->string('plan')->toString())
            ->first();

        if ($plan === null) {
            abort(422, 'This subscription plan is not available.');
        }

        $subscriptionTermEnded = $farm->subscription_grace_ends_at !== null
            && now()->greaterThan($farm->subscription_grace_ends_at);
        $paymentSince = $subscriptionTermEnded
            ? now()
            : ($farm->subscription_started_at ?? $farm->created_at);
        $latestPaidPayment = Payment::query()
            ->where('farm_id', $farm->id)
            ->where('status', 'paid')
            ->whereNotNull('paid_at')
            ->where('paid_at', '>=', $paymentSince)
            ->orderByDesc('paid_at')
            ->first();
        $hasPaidForSelectedPlan = $latestPaidPayment !== null
            && $latestPaidPayment->plan_code === $plan->code;

        if (! $plan->active && ! $hasPaidForSelectedPlan) {
            abort(422, 'This subscription plan is not available.');
        }

        if ($latestPaidPayment !== null && ! $hasPaidForSelectedPlan) {
            abort(422, 'The latest successful payment belongs to a different subscription plan.');
        }

        if ($hasPaidForSelectedPlan) {
            // The verified payment record and its immutable term snapshot own the
            // paid-term dates. Never compare against a mutable catalogue price or
            // extend the term a second time from this selection endpoint.
        } elseif ((float) $plan->amount > 0) {
            abort(422, 'A successful payment for this subscription term is required.');
        } elseif ($farm->subscription_plan !== $plan->code || $farm->subscription_expires_at === null || $subscriptionTermEnded) {
            $now = now();
            $expiresAt = $now->copy()->addDays(max((int) $plan->duration_days, 1));
            $farm->forceFill([
                'subscription_started_at' => $now,
                'subscription_expires_at' => $expiresAt,
                'subscription_grace_ends_at' => $expiresAt->copy()->addDays(max((int) $plan->grace_period_days, 0)),
            ])->save();
        }

        $farm->update(['subscription_plan' => $plan->code]);

        return response()->json(['farm' => new FarmResource($farm->fresh())]);
    }

    private function isFarmOwner(User $user, Farm $farm): bool
    {
        if ($user->role !== 'farmOwner') {
            return false;
        }

        $membership = $user->farms()->where('farms.id', $farm->id)->first();

        return $membership !== null
            && ((int) $farm->created_by === (int) $user->id
                || ($membership->pivot->role ?? null) === 'farmOwner');
    }
}
