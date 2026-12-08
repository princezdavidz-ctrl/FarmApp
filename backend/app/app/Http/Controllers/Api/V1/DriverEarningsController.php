<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\DriverEarningAudit;
use App\Models\DriverEarning;
use App\Models\DriverProfile;
use App\Models\TransportRequest;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class DriverEarningsController extends Controller
{
    public function mine(Request $request): JsonResponse
    {
        $driver = $request->user()->driverProfile()->firstOrFail();
        abort_unless($driver->status === 'approved', 403, 'An approved driver account is required.');

        $base = DriverEarning::query()->where('driver_profile_id', $driver->id);
        $summary = [
            'gross_total' => (float) (clone $base)->sum('gross_amount'),
            'commission_total' => (float) (clone $base)->sum('commission_amount'),
            'net_total' => (float) (clone $base)->sum('net_amount'),
            'pending_review' => (float) (clone $base)->where('status', 'pending_review')->sum('net_amount'),
            'approved_unpaid' => (float) (clone $base)->where('status', 'approved')->sum('net_amount'),
            'paid_total' => (float) (clone $base)->where('status', 'paid')->sum('net_amount'),
        ];
        $items = (clone $base)->with('transportRequest:id,service_type,pickup_address,destination_address,completed_at')
            ->latest()->paginate(20);

        return response()->json([
            'summary' => $summary,
            'data' => $items->getCollection()->map(fn (DriverEarning $earning): array => $this->earningData($earning))->values(),
            'meta' => [
                'current_page' => $items->currentPage(),
                'last_page' => $items->lastPage(),
                'per_page' => $items->perPage(),
                'total' => $items->total(),
            ],
        ]);
    }

    public function eligibleDeliveries(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $items = TransportRequest::query()
            ->with('driver.user:id,name,phone')
            ->where('status', 'completed')
            ->whereNotNull('driver_profile_id')
            ->whereDoesntHave('driverEarning')
            ->latest('completed_at')
            ->paginate(25);

        return response()->json([
            'data' => $items->getCollection()->map(fn (TransportRequest $transport): array => [
                'id' => (string) $transport->id,
                'driver_profile_id' => (string) $transport->driver_profile_id,
                'driver_name' => $transport->driver?->user?->name,
                'driver_phone' => $transport->driver?->user?->phone,
                'service_type' => $transport->service_type,
                'pickup_address' => $transport->pickup_address,
                'destination_address' => $transport->destination_address,
                'completed_at' => $transport->completed_at?->toIso8601String(),
            ])->values(),
            'meta' => ['current_page' => $items->currentPage(), 'last_page' => $items->lastPage(), 'total' => $items->total()],
        ]);
    }

    public function adminIndex(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $filters = $request->validate([
            'status' => ['sometimes', Rule::in(['pending_review', 'approved', 'paid'])],
            'search' => ['sometimes', 'string', 'max:255'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $items = DriverEarning::query()->with([
            'driver.user:id,name,email,phone',
            'transportRequest:id,service_type,pickup_address,destination_address,completed_at',
        ])
            ->when(isset($filters['status']), fn ($query) => $query->where('status', $filters['status']))
            ->when(! empty($filters['search']), function ($query) use ($filters): void {
                $term = trim($filters['search']);
                $query->where(function ($search) use ($term): void {
                    $search->where('payout_reference', 'like', "%{$term}%")
                        ->orWhereHas('driver.user', fn ($user) => $user->where('name', 'like', "%{$term}%")->orWhere('phone', 'like', "%{$term}%"))
                        ->orWhereHas('transportRequest', fn ($transport) => $transport->where('id', is_numeric($term) ? (int) $term : 0));
                });
            })
            ->latest()->paginate($filters['per_page'] ?? 25);

        return response()->json([
            'summary' => [
                'pending_review' => (float) DriverEarning::query()->where('status', 'pending_review')->sum('net_amount'),
                'approved_unpaid' => (float) DriverEarning::query()->where('status', 'approved')->sum('net_amount'),
                'paid_total' => (float) DriverEarning::query()->where('status', 'paid')->sum('net_amount'),
            ],
            'data' => $items->getCollection()->map(fn (DriverEarning $earning): array => $this->earningData($earning, true))->values(),
            'meta' => ['current_page' => $items->currentPage(), 'last_page' => $items->lastPage(), 'total' => $items->total()],
        ]);
    }

    public function record(Request $request, TransportRequest $transportRequest): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'gross_amount' => ['required', 'numeric', 'gt:0', 'max:9999999999'],
            'commission_amount' => ['required', 'numeric', 'gte:0', 'max:9999999999'],
            'finance_note' => ['nullable', 'string', 'max:2000'],
        ]);
        abort_unless($transportRequest->status === 'completed' && $transportRequest->driver_profile_id !== null, 409, 'Only completed deliveries assigned to a driver can be recorded.');
        abort_if(DriverEarning::query()->where('transport_request_id', $transportRequest->id)->exists(), 409, 'An earning record already exists for this delivery.');
        $gross = round((float) $data['gross_amount'], 2);
        $commission = round((float) $data['commission_amount'], 2);
        abort_if($commission > $gross, 422, 'Commission cannot exceed the gross fare.');

        $earning = DB::transaction(function () use ($request, $transportRequest, $data, $gross, $commission): DriverEarning {
            $locked = TransportRequest::query()->whereKey($transportRequest->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'completed' && $locked->driver_profile_id !== null, 409, 'The delivery is no longer eligible for an earning record.');
            abort_if(DriverEarning::query()->where('transport_request_id', $locked->id)->exists(), 409, 'An earning record already exists for this delivery.');
            $earning = DriverEarning::query()->create([
                'transport_request_id' => $locked->id,
                'driver_profile_id' => $locked->driver_profile_id,
                'gross_amount' => $gross,
                'commission_amount' => $commission,
                'net_amount' => round($gross - $commission, 2),
                'currency' => 'KES',
                'status' => 'pending_review',
                'created_by' => $request->user()->id,
                'finance_note' => $data['finance_note'] ?? null,
            ]);
            DriverEarningAudit::query()->create([
                'driver_earning_id' => $earning->id,
                'actor_user_id' => $request->user()->id,
                'action' => 'earning_recorded',
                'metadata' => ['transport_request_id' => $transportRequest->id, 'gross_amount' => $gross, 'commission_amount' => $commission, 'net_amount' => $earning->net_amount],
            ]);
            return $earning;
        });

        return response()->json(['earning' => $this->earningData($earning)], 201);
    }

    public function approve(Request $request, DriverEarning $earning): JsonResponse
    {
        $this->authorizeGlobal($request);
        $updated = DB::transaction(function () use ($request, $earning): DriverEarning {
            $locked = DriverEarning::query()->whereKey($earning->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'pending_review', 409, 'Only earnings awaiting review can be approved.');
            $locked->update(['status' => 'approved', 'approved_by' => $request->user()->id, 'approved_at' => now()]);
            $updated = $locked->fresh();
            DriverEarningAudit::query()->create(['driver_earning_id' => $updated->id, 'actor_user_id' => $request->user()->id, 'action' => 'earning_approved', 'metadata' => ['net_amount' => $updated->net_amount]]);
            return $updated;
        });
        return response()->json(['earning' => $this->earningData($updated)]);
    }

    public function markPaid(Request $request, DriverEarning $earning): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'payout_reference' => ['required', 'string', 'max:100', 'unique:driver_earnings,payout_reference'],
            'finance_note' => ['nullable', 'string', 'max:2000'],
        ]);
        $updated = DB::transaction(function () use ($request, $earning, $data): DriverEarning {
            $locked = DriverEarning::query()->whereKey($earning->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'approved', 409, 'Only approved earnings can be marked paid.');
            $locked->update([
                'status' => 'paid',
                'paid_by' => $request->user()->id,
                'paid_at' => now(),
                'payout_reference' => trim($data['payout_reference']),
                'finance_note' => $data['finance_note'] ?? $locked->finance_note,
            ]);
            $updated = $locked->fresh();
            DriverEarningAudit::query()->create(['driver_earning_id' => $updated->id, 'actor_user_id' => $request->user()->id, 'action' => 'earning_marked_paid', 'metadata' => ['payout_reference' => $updated->payout_reference, 'net_amount' => $updated->net_amount]]);
            return $updated;
        });
        return response()->json(['earning' => $this->earningData($updated)]);
    }

    private function earningData(DriverEarning $earning, bool $includeDriver = false): array
    {
        $earning->loadMissing('transportRequest');
        return [
            'id' => (string) $earning->id,
            'transport_request_id' => (string) $earning->transport_request_id,
            'driver_profile_id' => (string) $earning->driver_profile_id,
            'driver_name' => $includeDriver ? $earning->driver?->user?->name : null,
            'driver_phone' => $includeDriver ? $earning->driver?->user?->phone : null,
            'gross_amount' => (float) $earning->gross_amount,
            'commission_amount' => (float) $earning->commission_amount,
            'net_amount' => (float) $earning->net_amount,
            'currency' => $earning->currency,
            'status' => $earning->status,
            'payout_reference' => $earning->payout_reference,
            'paid_at' => $earning->paid_at?->toIso8601String(),
            'approved_at' => $earning->approved_at?->toIso8601String(),
            'service_type' => $earning->transportRequest?->service_type,
            'pickup_address' => $earning->transportRequest?->pickup_address,
            'destination_address' => $earning->transportRequest?->destination_address,
            'completed_at' => $earning->transportRequest?->completed_at?->toIso8601String(),
        ];
    }

    private function authorizeGlobal(Request $request): void
    {
        abort_unless((bool) $request->user()->is_global_crm_admin, 403, 'Only the central CRM administrator can access driver finance.');
    }
}
