<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\DriverProfile;
use App\Models\Farm;
use App\Models\SupplierProfile;
use App\Models\TransportRequest;
use App\Models\BuyerNotification;
use App\Models\PigInquiry;
use App\Models\SupplierProductOrder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class TransportRequestController extends Controller
{
    public function createForFarm(Request $request, Farm $farm): JsonResponse
    {
        abort_unless(
            $request->user()->farms()->whereKey($farm->id)->exists(),
            403,
            'You do not have access to this farm.',
        );

        return $this->create($request, ['farm_id' => $farm->id]);
    }

    public function createForSupplier(Request $request): JsonResponse
    {
        $profile = $request->user()->supplierProfile()->firstOrFail();
        abort_unless(
            $profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(),
            403,
            'An approved supplier account with an active subscription is required.',
        );

        return $this->create($request, ['supplier_profile_id' => $profile->id]);
    }

    public function farmRequests(Request $request, Farm $farm): JsonResponse
    {
        abort_unless(
            $request->user()->farms()->whereKey($farm->id)->exists(),
            403,
            'You do not have access to this farm.',
        );

        return $this->requestList(
            TransportRequest::query()->where('farm_id', $farm->id),
        );
    }

    public function supplierRequests(Request $request): JsonResponse
    {
        $profile = $request->user()->supplierProfile()->firstOrFail();

        return $this->requestList(
            TransportRequest::query()->where('supplier_profile_id', $profile->id),
        );
    }

    public function availableForDriver(Request $request): JsonResponse
    {
        $driver = $this->activeDriver($request);
        $activeRequest = TransportRequest::query()
            ->with(['requester:id,name,phone', 'driver.user:id,name,phone', 'supplierProductOrder'])
            ->where('driver_profile_id', $driver->id)
            ->whereIn('status', ['accepted', 'in_transit', 'arrived'])
            ->latest()
            ->first();
        $isOnline = $driver->available
            && $driver->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(15));
        $requests = collect();

        if ($isOnline && $activeRequest === null) {
            $requests = TransportRequest::query()
                ->with(['requester:id,name,phone', 'driver.user:id,name,phone'])
                ->where('status', 'open')
                ->where('vehicle_type', $driver->vehicle_type)
                ->whereIn('service_type', explode(',', $driver->service_types))
                ->latest()
                ->get()
                ->filter(fn (TransportRequest $transportRequest): bool =>
                    $this->distanceKm(
                        (float) $driver->latitude,
                        (float) $driver->longitude,
                        (float) $transportRequest->pickup_latitude,
                        (float) $transportRequest->pickup_longitude,
                    ) <= $transportRequest->radius_km
                )
                ->map(fn (TransportRequest $transportRequest): array =>
                    $this->requestData(
                        $transportRequest,
                        $this->distanceKm(
                            (float) $driver->latitude,
                            (float) $driver->longitude,
                            (float) $transportRequest->pickup_latitude,
                            (float) $transportRequest->pickup_longitude,
                        ),
                    )
                )
                ->values();
        }

        return response()->json([
            'data' => $requests,
            'active_request' => $activeRequest === null
                ? null
                : $this->requestData($activeRequest),
        ]);
    }

    public function driverHistory(Request $request): JsonResponse
    {
        $driver = $request->user()->driverProfile()->firstOrFail();
        abort_unless($driver->status === 'approved', 403, 'An approved driver account is required to view delivery history.');
        $base = TransportRequest::query()->where('driver_profile_id', $driver->id);
        $completed = (clone $base)->where('status', 'completed');
        $totalCompleted = (clone $completed)->count();
        $lastThirtyDays = (clone $completed)->where('completed_at', '>=', now()->subDays(30))->count();
        $activeCount = (clone $base)->whereIn('status', ['accepted', 'in_transit', 'arrived'])->count();

        $history = (clone $completed)
            ->with(['requester:id,name,phone'])
            ->latest('completed_at')
            ->paginate(20);

        return response()->json([
            'summary' => [
                'completed_deliveries' => $totalCompleted,
                'completed_last_30_days' => $lastThirtyDays,
                'active_deliveries' => $activeCount,
            ],
            'data' => $history->getCollection()
                ->map(fn (TransportRequest $item): array => $this->requestData($item))
                ->values(),
            'meta' => [
                'current_page' => $history->currentPage(),
                'last_page' => $history->lastPage(),
                'per_page' => $history->perPage(),
                'total' => $history->total(),
            ],
        ]);
    }

    public function accept(Request $request, TransportRequest $transportRequest): JsonResponse
    {
        $driver = $this->activeDriver($request);
        abort_unless(
            $driver->available && $driver->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(15)),
            409,
            'Go online and share a recent location before accepting a request.',
        );

        $accepted = DB::transaction(function () use ($driver, $transportRequest): bool {
            $lockedDriver = DriverProfile::query()
                ->whereKey($driver->id)
                ->lockForUpdate()
                ->firstOrFail();
            $lockedRequest = TransportRequest::query()
                ->whereKey($transportRequest->id)
                ->lockForUpdate()
                ->firstOrFail();
            if (! $lockedDriver->available
                || ! $lockedDriver->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(15))
                || TransportRequest::query()
                    ->where('driver_profile_id', $lockedDriver->id)
                    ->where('status', 'accepted')
                    ->exists()
                || $lockedRequest->status !== 'open'
                || $lockedRequest->vehicle_type !== $lockedDriver->vehicle_type
                || ! in_array($lockedRequest->service_type, explode(',', $lockedDriver->service_types), true)
                || $this->distanceKm(
                    (float) $lockedDriver->latitude,
                    (float) $lockedDriver->longitude,
                    (float) $lockedRequest->pickup_latitude,
                    (float) $lockedRequest->pickup_longitude,
                ) > $lockedRequest->radius_km) {
                return false;
            }

            $lockedRequest->update([
                'driver_profile_id' => $lockedDriver->id,
                'status' => 'accepted',
            ]);

            return true;
        });

        abort_unless($accepted, 409, 'This request is no longer available or does not match your vehicle and location.');

        $acceptedRequest = $transportRequest->fresh()->load('driver.user:id,name,phone');
        if ($acceptedRequest->pig_inquiry_id !== null) {
            BuyerNotification::notifyInquiry(
                PigInquiry::find($acceptedRequest->pig_inquiry_id),
                'driver_assigned',
                'Driver assigned',
                'A driver has accepted your delivery and will begin the journey soon.',
                'delivery',
            );
        }
        if ($acceptedRequest->supplier_product_order_id !== null) {
            $this->notifySupplierOrderBuyer($acceptedRequest, 'supplier_delivery_driver_assigned', 'Driver assigned', 'A driver has accepted the delivery for your supplier order.');
        }

        return response()->json([
            'data' => $this->requestData($acceptedRequest),
        ]);
    }

    public function updateStatus(Request $request, TransportRequest $transportRequest): JsonResponse
    {
        $data = $request->validate([
            'status' => ['required', Rule::in(['cancelled', 'in_transit', 'arrived', 'completed'])],
        ]);
        if ($data['status'] === 'completed') {
            $data += $request->validate([
                'delivery_confirmation' => ['required', 'string', 'min:3', 'max:1000'],
            ]);
        }

        $user = $request->user();
        if ($data['status'] === 'cancelled') {
            abort_unless($transportRequest->requester_user_id === $user->id, 404);
            abort_unless($transportRequest->status === 'open', 409, 'Only open requests can be cancelled.');
            $updates = ['status' => 'cancelled'];
        } else {
            $driver = $user->driverProfile()->firstOrFail();
            abort_unless($transportRequest->driver_profile_id === $driver->id, 404);
            $allowedPreviousStatuses = match ($data['status']) {
                'in_transit' => ['accepted'],
                'arrived' => ['in_transit'],
                'completed' => ['arrived'],
                default => [],
            };
            abort_unless(
                in_array($transportRequest->status, $allowedPreviousStatuses, true),
                409,
                'The delivery must follow accepted, in transit, arrived, then completed.',
            );

            $updates = ['status' => $data['status']];
            if ($data['status'] === 'arrived') {
                $updates['arrived_at'] = now();
            }
            if ($data['status'] === 'completed') {
                $updates['completed_at'] = now();
                $updates['delivery_confirmation'] = $data['delivery_confirmation'];
            }
        }
        $transportRequest->update($updates);
        if ($transportRequest->pig_inquiry_id !== null) {
            [$type, $title, $body] = match ($data['status']) {
                'in_transit' => ['delivery_in_transit', 'Delivery on the way', 'Your order has left the farm and is on its way.'],
                'arrived' => ['delivery_arrived', 'Driver has arrived', 'Your driver has arrived at the delivery destination.'],
                'completed' => ['delivery_completed', 'Delivery completed', 'Your order was marked delivered. Review the delivery confirmation in your delivery details.'],
                'cancelled' => ['delivery_cancelled', 'Delivery cancelled', 'The transport request was cancelled.'],
                default => ['delivery_update', 'Delivery update', 'Your delivery status has changed.'],
            };
            BuyerNotification::notifyInquiry(
                PigInquiry::find($transportRequest->pig_inquiry_id),
                $type,
                $title,
                $body,
                'delivery',
            );
        }
        if ($transportRequest->supplier_product_order_id !== null) {
            [$type, $title, $body] = match ($data['status']) {
                'in_transit' => ['supplier_delivery_in_transit', 'Supplier order on the way', 'Your supplier order has been picked up and is on its way.'],
                'arrived' => ['supplier_delivery_arrived', 'Driver has arrived', 'The driver has arrived at your delivery destination.'],
                'completed' => ['supplier_delivery_completed', 'Supplier order delivered', 'Your supplier order delivery has been completed.'],
                'cancelled' => ['supplier_delivery_cancelled', 'Supplier delivery cancelled', 'The transport request for your supplier order was cancelled.'],
                default => ['supplier_delivery_update', 'Supplier delivery update', 'Your supplier order delivery status has changed.'],
            };
            $this->notifySupplierOrderBuyer($transportRequest, $type, $title, $body);
        }

        return response()->json(['data' => $this->requestData($transportRequest->fresh())]);
    }

    private function create(Request $request, array $owner): JsonResponse
    {
        $data = $request->validate([
            'service_type' => ['required', Rule::in(['herd', 'supplies'])],
            'vehicle_type' => ['required', 'string', 'max:100'],
            'pickup_latitude' => ['required', 'numeric', 'between:-90,90'],
            'pickup_longitude' => ['required', 'numeric', 'between:-180,180'],
            'pickup_address' => ['required', 'string', 'max:255'],
            'destination_latitude' => ['required', 'numeric', 'between:-90,90'],
            'destination_longitude' => ['required', 'numeric', 'between:-180,180'],
            'destination_address' => ['required', 'string', 'max:255'],
            'load_description' => ['nullable', 'string', 'max:255'],
            'radius_km' => ['sometimes', 'integer', 'min:1', 'max:100'],
            'pig_inquiry_id' => ['nullable', 'integer', 'exists:pig_inquiries,id'],
            'supplier_product_order_id' => ['nullable', 'integer', 'exists:supplier_product_orders,id'],
        ]);
        $inquiryId = $data['pig_inquiry_id'] ?? null;
        $supplierOrderId = $data['supplier_product_order_id'] ?? null;
        unset($data['pig_inquiry_id'], $data['supplier_product_order_id']);
        abort_unless(! ($inquiryId !== null && $supplierOrderId !== null), 422, 'A delivery request can be linked to either a livestock inquiry or a supplier product order, not both.');

        if ($inquiryId !== null) {
            abort_unless(isset($owner['farm_id']), 422, 'Only a farm transport request can be linked to a buyer inquiry.');
            $inquiry = PigInquiry::query()->with('listing')->findOrFail($inquiryId);
            abort_unless(
                $inquiry->status === 'accepted'
                    && (int) $inquiry->listing?->farm_id === (int) $owner['farm_id']
                    && ! $inquiry->transportRequest()->exists(),
                409,
                'The buyer inquiry must be accepted by this farm and must not already have transport assigned.',
            );
        }

        if ($supplierOrderId !== null) {
            abort_unless(isset($owner['supplier_profile_id']) && $data['service_type'] === 'supplies', 422, 'Only a supplier can request supplies delivery for a supplier product order.');
        }

        $transportRequest = DB::transaction(function () use ($data, $owner, $request, $inquiryId, $supplierOrderId): TransportRequest {
            if ($supplierOrderId !== null) {
                $order = SupplierProductOrder::query()->whereKey($supplierOrderId)->lockForUpdate()->firstOrFail();
                abort_unless(
                    (int) $order->supplier_profile_id === (int) $owner['supplier_profile_id']
                        && $order->status === 'ready_for_pickup'
                        && $order->payments()->where('status', 'paid')->exists()
                        && ! $order->transportRequest()->exists(),
                    409,
                    'Only a paid order marked ready for pickup by this supplier, without an existing delivery request, can be dispatched.',
                );
            }

            return TransportRequest::create([
                ...$data,
                ...$owner,
                'requester_user_id' => $request->user()->id,
                'radius_km' => $data['radius_km'] ?? 25,
                'status' => 'open',
                'pig_inquiry_id' => $inquiryId,
                'supplier_product_order_id' => $supplierOrderId,
            ]);
        });

        if ($transportRequest->supplier_product_order_id !== null) {
            $this->notifySupplierOrderBuyer(
                $transportRequest,
                'supplier_delivery_arranged',
                'Delivery arranged',
                'The supplier has arranged a driver request for your order. You will receive updates as a driver accepts and completes the delivery.',
            );
        }

        return response()->json(['data' => $this->requestData($transportRequest)], 201);
    }

    private function requestList($query): JsonResponse
    {
        return response()->json([
            'data' => $query->with(['requester:id,name,phone', 'driver.user:id,name,phone'])->latest()->limit(100)->get()
                ->map(fn (TransportRequest $transportRequest): array => $this->requestData($transportRequest)),
        ]);
    }

    private function activeDriver(Request $request): DriverProfile
    {
        $driver = $request->user()->driverProfile()->firstOrFail();
        abort_unless(
            $driver->status === 'approved' && $driver->subscription_expires_at?->isFuture(),
            403,
            'An approved driver account with an active subscription is required.',
        );

        return $driver;
    }

    private function requestData(TransportRequest $transportRequest, ?float $distance = null): array
    {
        $requester = $transportRequest->requester;
        $driver = $transportRequest->driver?->user;

        return [
            'id' => (string) $transportRequest->id,
            'service_type' => $transportRequest->service_type,
            'vehicle_type' => $transportRequest->vehicle_type,
            'pickup_latitude' => $transportRequest->pickup_latitude,
            'pickup_longitude' => $transportRequest->pickup_longitude,
            'pickup_address' => $transportRequest->pickup_address,
            'destination_latitude' => $transportRequest->destination_latitude,
            'destination_longitude' => $transportRequest->destination_longitude,
            'destination_address' => $transportRequest->destination_address,
            'load_description' => $transportRequest->load_description,
            'radius_km' => $transportRequest->radius_km,
            'distance_km' => $distance === null ? null : round($distance, 1),
            'status' => $transportRequest->status,
            'arrived_at' => $transportRequest->arrived_at?->toIso8601String(),
            'completed_at' => $transportRequest->completed_at?->toIso8601String(),
            'delivery_confirmation' => $transportRequest->delivery_confirmation,
            'pig_inquiry_id' => $transportRequest->pig_inquiry_id === null ? null : (string) $transportRequest->pig_inquiry_id,
            'supplier_product_order_id' => $transportRequest->supplier_product_order_id === null ? null : (string) $transportRequest->supplier_product_order_id,
            'driver_latitude' => in_array($transportRequest->status, ['accepted', 'in_transit'], true)
                && $transportRequest->driver?->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(5))
                    ? $transportRequest->driver->latitude
                    : null,
            'driver_longitude' => in_array($transportRequest->status, ['accepted', 'in_transit'], true)
                && $transportRequest->driver?->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(5))
                    ? $transportRequest->driver->longitude
                    : null,
            'driver_location_updated_at' => in_array($transportRequest->status, ['accepted', 'in_transit'], true)
                && $transportRequest->driver?->location_updated_at?->greaterThanOrEqualTo(now()->subMinutes(5))
                    ? $transportRequest->driver->location_updated_at?->toIso8601String()
                    : null,
            'created_at' => $transportRequest->created_at?->toIso8601String(),
            'driver_profile_id' => $transportRequest->driver_profile_id === null
                ? null
                : (string) $transportRequest->driver_profile_id,
            'requester_name' => $requester?->name,
            'requester_phone' => $requester?->phone,
            'driver_name' => $driver?->name,
            'driver_phone' => $driver?->phone,
        ];
    }

    private function notifySupplierOrderBuyer(TransportRequest $transportRequest, string $type, string $title, string $body): void
    {
        $order = SupplierProductOrder::query()->with('buyer')->find($transportRequest->supplier_product_order_id);
        $buyerUserId = $order?->buyer?->user_id;
        if ($buyerUserId === null) return;

        BuyerNotification::create([
            'buyer_user_id' => $buyerUserId,
            'transport_request_id' => $transportRequest->id,
            'type' => $type,
            'title' => $title,
            'body' => $body,
            'action_route' => '/buyer/orders',
        ]);
    }

    private function distanceKm(float $lat1, float $lng1, float $lat2, float $lng2): float
    {
        $deltaLat = deg2rad($lat2 - $lat1);
        $deltaLng = deg2rad($lng2 - $lng1);

        return 6371 * 2 * asin(sqrt(
            pow(sin($deltaLat / 2), 2)
            + cos(deg2rad($lat1)) * cos(deg2rad($lat2))
            * pow(sin($deltaLng / 2), 2),
        ));
    }
}
