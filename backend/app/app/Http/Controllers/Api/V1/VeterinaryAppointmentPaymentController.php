<?php

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\MpesaGatewayException;
use App\Http\Controllers\Controller;
use App\Models\VeterinaryAppointment;
use App\Models\VeterinaryAppointmentPayment;
use App\Models\VeterinaryAppointmentPaymentEvent;
use App\Services\Payments\MpesaService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\Rule;
use Throwable;

class VeterinaryAppointmentPaymentController extends Controller
{
    public function index(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        $this->authorizeFarmAccess($request, $veterinaryAppointment);

        $payments = $veterinaryAppointment->payments()->latest()->get();

        return response()->json(['data' => $payments->map(fn (VeterinaryAppointmentPayment $payment): array => $this->paymentData($payment))->values()]);
    }

    public function store(Request $request, VeterinaryAppointment $veterinaryAppointment, MpesaService $mpesa): JsonResponse
    {
        $this->authorizeFarmAccess($request, $veterinaryAppointment);
        $data = $request->validate([
            'phone' => ['required', 'string', 'regex:/^(\\+?254|0)[0-9\\s-]{9,}$/'],
        ]);
        $phone = $this->normalizeKenyanPhone($data['phone']);
        abort_unless($phone !== null, 422, 'Use a valid Kenyan M-Pesa phone number.');

        $payment = DB::transaction(function () use ($request, $veterinaryAppointment, $phone): VeterinaryAppointmentPayment {
            $appointment = VeterinaryAppointment::query()->lockForUpdate()->with(['farm', 'veterinarian.user'])->findOrFail($veterinaryAppointment->id);
            abort_unless($appointment->status === 'confirmed', 409, 'The veterinarian must confirm the appointment before payment.');
            abort_unless((float) $appointment->service_price_snapshot > 0, 422, 'This appointment has no payable service price.');
            abort_unless(strtoupper((string) $appointment->service_currency_snapshot) === 'KES', 422, 'Consultation checkout currently supports KES only.');

            $paid = $appointment->payments()->whereIn('status', ['paid', 'partially_refunded', 'refunded'])->latest()->first();
            if ($paid) {
                return $paid;
            }

            $open = $appointment->payments()->whereIn('status', ['pending', 'initiated'])->latest()->first();
            if ($open) {
                return $open;
            }

            $payment = VeterinaryAppointmentPayment::create([
                'veterinary_appointment_id' => $appointment->id,
                'farm_id' => $appointment->farm_id,
                'veterinarian_profile_id' => $appointment->veterinarian_profile_id,
                'payer_user_id' => $request->user()->id,
                'service_name_snapshot' => $appointment->service_name_snapshot ?: $appointment->service_type,
                'clinic_name_snapshot' => $appointment->veterinarian?->clinic_name ?: 'Veterinary provider',
                'farm_name_snapshot' => $appointment->farm?->name ?: 'Farm',
                'provider_name_snapshot' => $appointment->veterinarian?->user?->name ?: 'Veterinarian',
                'amount' => $appointment->service_price_snapshot,
                'currency' => strtoupper((string) $appointment->service_currency_snapshot),
                'phone' => $phone,
                'status' => 'pending',
                'refund_status' => 'none',
            ]);
            $this->event($payment, $request->user()->id, 'payment_created', ['amount' => $payment->amount, 'currency' => $payment->currency]);

            return $payment;
        });

        if ($payment->status !== 'pending' || $payment->checkout_request_id !== null) {
            return response()->json(['payment' => $this->paymentData($payment)], $payment->status === 'pending' ? 202 : 200);
        }

        try {
            $response = $mpesa->initiate($payment);
            $payment->update([
                'merchant_request_id' => $response['MerchantRequestID'],
                'checkout_request_id' => $response['CheckoutRequestID'],
                'status' => 'initiated',
                'result_description' => $response['CustomerMessage'] ?? 'STK prompt sent. Complete payment on your phone.',
            ]);
            $this->event($payment, $request->user()->id, 'stk_prompt_sent');
        } catch (MpesaGatewayException $exception) {
            $payment->update(['status' => 'failed', 'result_description' => 'Safaricom rejected the payment request.']);
            $this->event($payment, $request->user()->id, 'payment_initiation_rejected', ['provider_code' => $exception->providerCode]);
            Log::warning('Safaricom rejected a veterinary consultation payment.', [
                'payment_id' => $payment->id,
                'appointment_id' => $payment->veterinary_appointment_id,
                'stage' => $exception->stage,
                'provider_code' => $exception->providerCode,
            ]);

            return response()->json(['message' => 'Safaricom could not start the payment. You may try again.', 'payment' => $this->paymentData($payment->fresh())], 502);
        } catch (ConnectionException|Throwable $exception) {
            // The request may have reached Safaricom. Keep it open so the payer is not prompted to create a duplicate charge.
            $payment->update(['result_description' => 'Payment initiation is unconfirmed. Check the payment status before trying again.']);
            $this->event($payment, $request->user()->id, 'payment_initiation_unconfirmed');
            Log::warning('Veterinary consultation payment initiation is unconfirmed.', [
                'payment_id' => $payment->id,
                'appointment_id' => $payment->veterinary_appointment_id,
                'exception' => class_basename($exception),
            ]);

            return response()->json(['message' => 'We could not confirm whether Safaricom received the request. Do not start another payment; refresh this payment status.', 'payment' => $this->paymentData($payment->fresh())], 202);
        }

        return response()->json(['payment' => $this->paymentData($payment->fresh())], 201);
    }

    public function show(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        $this->authorizePaymentAccess($request, $payment);

        return response()->json(['payment' => $this->paymentData($payment->fresh())]);
    }

    public function events(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        if (! (bool) $request->user()->is_global_crm_admin) {
            $this->authorizePaymentAccess($request, $payment);
        }

        $events = $payment->events()->with('actor:id,name')->latest()->paginate(50);

        return response()->json([
            'data' => $events->getCollection()->map(fn ($event): array => [
                'id' => (string) $event->id,
                'event' => $event->event,
                'actor_name' => $event->actor?->name ?? 'System',
                'metadata' => $event->metadata ?? [],
                'created_at' => $event->created_at?->toIso8601String(),
            ])->values(),
            'meta' => ['current_page' => $events->currentPage(), 'last_page' => $events->lastPage(), 'total' => $events->total()],
        ]);
    }

    public function invoice(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        $this->authorizePaymentAccess($request, $payment);
        abort_unless(in_array($payment->status, ['paid', 'partially_refunded', 'refunded'], true) && $payment->invoice_number, 409, 'An invoice is available after payment has been verified.');

        return response()->json(['invoice' => [
            'invoice_number' => $payment->invoice_number,
            'issued_at' => $payment->paid_at?->toIso8601String(),
            'status' => $payment->status,
            'currency' => $payment->currency,
            'amount' => $payment->amount,
            'service' => $payment->service_name_snapshot,
            'clinic' => $payment->clinic_name_snapshot,
            'farm_name' => $payment->farm_name_snapshot,
            'provider_name' => $payment->provider_name_snapshot,
            'farm_name' => $payment->farm_name_snapshot,
            'provider_name' => $payment->provider_name_snapshot,
            'veterinarian' => $payment->provider_name_snapshot,
            'farm' => $payment->farm_name_snapshot,
            'appointment_id' => (string) $payment->veterinary_appointment_id,
            'scheduled_at' => $payment->appointment?->scheduled_at?->toIso8601String(),
            'payer' => $payment->payer?->name,
            'phone' => $payment->phone,
            'payment_method' => 'M-Pesa',
            'mpesa_receipt' => $payment->mpesa_receipt,
            'paid_at' => $payment->paid_at?->toIso8601String(),
            'refund_status' => $payment->refund_status,
            'refund_amount' => $payment->refund_amount,
            'refund_external_reference' => $payment->refund_external_reference,
        ]]);
    }

    public function requestRefund(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        $this->authorizePaymentAccess($request, $payment);
        $data = $request->validate(['reason' => ['required', 'string', 'min:10', 'max:2000']]);

        DB::transaction(function () use ($request, $payment, $data): void {
            $locked = VeterinaryAppointmentPayment::query()->lockForUpdate()->findOrFail($payment->id);
            abort_unless($locked->status === 'paid' && $locked->refund_status === 'none', 409, 'Only a paid consultation without an existing refund request can be refunded.');
            $locked->update([
                'refund_status' => 'requested',
                'refund_reason' => $data['reason'],
                'refund_requested_at' => now(),
            ]);
            $this->event($locked, $request->user()->id, 'refund_requested');
        });

        return response()->json(['payment' => $this->paymentData($payment->fresh())], 202);
    }

    public function reviewRefund(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        $profile = $request->user()->veterinarianProfile()->firstOrFail();
        abort_unless((int) $profile->id === (int) $payment->veterinarian_profile_id, 404);
        $data = $request->validate([
            'decision' => ['required', Rule::in(['approve', 'reject'])],
            'note' => ['required', 'string', 'min:5', 'max:2000'],
        ]);

        DB::transaction(function () use ($request, $payment, $data): void {
            $locked = VeterinaryAppointmentPayment::query()->lockForUpdate()->findOrFail($payment->id);
            abort_unless($locked->refund_status === 'requested', 409, 'This refund request is no longer awaiting review.');
            $locked->update([
                'refund_status' => $data['decision'] === 'approve' ? 'approved' : 'rejected',
                'refund_review_note' => $data['note'],
                'refund_reviewed_by' => $request->user()->id,
                'refund_reviewed_at' => now(),
            ]);
            $this->event($locked, $request->user()->id, 'refund_'.$data['decision'], ['note' => $data['note']]);
        });

        return response()->json(['payment' => $this->paymentData($payment->fresh())]);
    }

    public function adminIndex(Request $request): JsonResponse
    {
        $this->authorizeFinanceAdmin($request);
        $filters = $request->validate([
            'search' => ['sometimes', 'string', 'max:255'],
            'status' => ['sometimes', Rule::in(['all', 'pending', 'initiated', 'paid', 'failed', 'partially_refunded', 'refunded'])],
            'refund_status' => ['sometimes', Rule::in(['all', 'none', 'requested', 'approved', 'rejected', 'partially_refunded', 'refunded'])],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $items = VeterinaryAppointmentPayment::query()
            ->with(['appointment:id,scheduled_at', 'farm:id,name', 'veterinarian.user:id,name', 'payer:id,name'])
            ->when(($filters['status'] ?? 'all') !== 'all', fn ($query) => $query->where('status', $filters['status']))
            ->when(($filters['refund_status'] ?? 'all') !== 'all', fn ($query) => $query->where('refund_status', $filters['refund_status']))
            ->when(! empty($filters['search']), function ($query) use ($filters): void {
                $term = trim($filters['search']);
                $query->where(fn ($search) => $search
                    ->where('invoice_number', 'like', "%{$term}%")
                    ->orWhere('mpesa_receipt', 'like', "%{$term}%")
                    ->orWhere('checkout_request_id', 'like', "%{$term}%")
                    ->orWhere('farm_name_snapshot', 'like', "%{$term}%")
                    ->orWhere('clinic_name_snapshot', 'like', "%{$term}%"));
            })
            ->latest()
            ->paginate($filters['per_page'] ?? 25);

        return response()->json([
            'data' => $items->getCollection()->map(fn (VeterinaryAppointmentPayment $item): array => $this->paymentData($item))->values(),
            'meta' => ['current_page' => $items->currentPage(), 'last_page' => $items->lastPage(), 'total' => $items->total()],
            'summary' => [
                'paid_kes' => (float) VeterinaryAppointmentPayment::query()->whereIn('status', ['paid', 'partially_refunded'])->where('currency', 'KES')->sum('amount'),
                'refund_requests' => VeterinaryAppointmentPayment::query()->where('refund_status', 'requested')->count(),
                'approved_refunds' => VeterinaryAppointmentPayment::query()->where('refund_status', 'approved')->count(),
                'refunded_kes' => (float) VeterinaryAppointmentPayment::query()->whereIn('refund_status', ['refunded', 'partially_refunded'])->sum('refund_amount'),
            ],
        ]);
    }

    public function recordRefund(Request $request, VeterinaryAppointmentPayment $payment): JsonResponse
    {
        $this->authorizeFinanceAdmin($request);
        $data = $request->validate([
            'amount' => ['required', 'numeric', 'gt:0', 'lte:'.$payment->amount],
            'external_reference' => ['required', 'string', 'max:120'],
            'notes' => ['required', 'string', 'min:5', 'max:2000'],
        ]);

        DB::transaction(function () use ($request, $payment, $data): void {
            $locked = VeterinaryAppointmentPayment::query()->lockForUpdate()->findOrFail($payment->id);
            abort_unless($locked->refund_status === 'approved', 409, 'The veterinarian must approve the refund before Finance records its external settlement.');
            $amount = round((float) $data['amount'], 2);
            abort_unless($amount <= (float) $locked->amount, 422, 'Refund cannot exceed the original payment.');
            $locked->update([
                'refund_status' => $amount < (float) $locked->amount ? 'partially_refunded' : 'refunded',
                'status' => $amount < (float) $locked->amount ? 'partially_refunded' : 'refunded',
                'refund_amount' => $amount,
                'refund_external_reference' => $data['external_reference'],
                'refund_notes' => $data['notes'],
                'refunded_by' => $request->user()->id,
                'refunded_at' => now(),
            ]);
            $this->event($locked, $request->user()->id, 'refund_recorded', [
                'amount' => $amount,
                'external_reference' => $data['external_reference'],
            ]);
        });

        return response()->json(['payment' => $this->paymentData($payment->fresh())]);
    }

    private function authorizeFarmAccess(Request $request, VeterinaryAppointment $appointment): void
    {
        abort_unless($request->user()->farms()->whereKey($appointment->farm_id)->exists(), 403, 'You do not have access to this farm.');
    }

    private function authorizePaymentAccess(Request $request, VeterinaryAppointmentPayment $payment): void
    {
        abort_unless($request->user()->farms()->whereKey($payment->farm_id)->exists(), 404);
    }

    private function authorizeFinanceAdmin(Request $request): void
    {
        abort_unless((bool) $request->user()->is_global_crm_admin, 403, 'Only the central Finance administrator can manage consultation refunds.');
    }

    private function event(VeterinaryAppointmentPayment $payment, ?int $actorId, string $event, array $metadata = []): void
    {
        VeterinaryAppointmentPaymentEvent::create([
            'veterinary_appointment_payment_id' => $payment->id,
            'actor_user_id' => $actorId,
            'event' => $event,
            'metadata' => $metadata ?: null,
        ]);
    }

    private function paymentData(VeterinaryAppointmentPayment $payment): array
    {
        return [
            'id' => (string) $payment->id,
            'appointment_id' => (string) $payment->veterinary_appointment_id,
            'farm_id' => (string) $payment->farm_id,
            'service' => $payment->service_name_snapshot,
            'clinic' => $payment->clinic_name_snapshot,
            'amount' => $payment->amount,
            'currency' => $payment->currency,
            'phone' => $payment->phone,
            'status' => $payment->status,
            'result_description' => $payment->result_description,
            'mpesa_receipt' => $payment->mpesa_receipt,
            'paid_at' => $payment->paid_at?->toIso8601String(),
            'invoice_number' => $payment->invoice_number,
            'refund_status' => $payment->refund_status,
            'refund_reason' => $payment->refund_reason,
            'refund_review_note' => $payment->refund_review_note,
            'refund_amount' => $payment->refund_amount,
            'refund_external_reference' => $payment->refund_external_reference,
            'refunded_at' => $payment->refunded_at?->toIso8601String(),
            'created_at' => $payment->created_at?->toIso8601String(),
        ];
    }

    private function normalizeKenyanPhone(string $phone): ?string
    {
        $digits = preg_replace('/\\D+/', '', $phone);
        if (str_starts_with($digits, '0')) {
            $digits = '254'.substr($digits, 1);
        }

        return preg_match('/^254[17]\\d{8}$/', $digits) ? $digits : null;
    }
}
