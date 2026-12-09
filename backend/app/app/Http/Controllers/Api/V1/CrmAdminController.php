<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Buyer;
use App\Models\CrmNotificationTemplate;
use App\Models\CustomerOrder;
use App\Models\Farm;
use App\Models\Payment;
use App\Models\SubscriptionPlan;
use App\Models\User;
use App\Models\VeterinarianProfile;
use App\Models\VeterinaryAppointment;
use App\Models\VeterinaryPayment;
use App\Models\VeterinarySubscriptionPlan;
use App\Models\FarmOwnerProspect;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class CrmAdminController extends Controller
{
    public function overview(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);

        $recentFarms = Farm::query()
            ->with(['users' => fn ($query) => $query
                ->where('users.role', 'farmOwner')
                ->select('users.id', 'users.name', 'users.email')])
            ->withCount('users')
            ->latest()
            ->limit(8)
            ->get()
            ->map(fn (Farm $farm): array => [
                'id' => (string) $farm->id,
                'name' => $farm->name,
                'location' => $farm->location,
                'account_type' => $farm->account_type,
                'created_at' => $farm->created_at?->toIso8601String(),
                'members_count' => (int) $farm->users_count,
                'owner' => $farm->users->first() ? [
                    'name' => $farm->users->first()->name,
                    'email' => $farm->users->first()->email,
                ] : null,
            ]);

        return response()->json(['data' => [
            'generated_at' => now()->toIso8601String(),
            'farms' => [
                'total' => Farm::query()->count(),
                'individual' => Farm::query()->where('account_type', 'individual')->count(),
                'corporate' => Farm::query()->where('account_type', 'corporate')->count(),
                'recent' => $recentFarms,
            ],
            'users' => [
                'total' => User::query()->count(),
                'farm_owners' => User::query()->where('role', 'farmOwner')->count(),
                'farm_managers' => User::query()->where('role', 'farmManager')->count(),
                'farm_workers' => User::query()->where('role', 'farmWorker')->count(),
                'new_last_30_days' => User::query()->where('created_at', '>=', now()->subDays(30))->count(),
            ],
            'marketplace' => [
                'buyers' => Buyer::query()->count(),
                'orders' => CustomerOrder::query()->count(),
                'pending_orders' => CustomerOrder::query()->where('status', 'pending')->count(),
            ],
            'payments' => [
                'collected_kes' => (float) Payment::query()->where('status', 'paid')->where('currency', 'KES')->sum('amount'),
                'pending' => Payment::query()->whereIn('status', ['pending', 'initiated'])->count(),
                'failed' => Payment::query()->where('status', 'failed')->count(),
            ],
        ]]);
    }


    public function subscriptions(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);

        $plans = SubscriptionPlan::query()->orderBy('amount')->get();
        $planNames = $plans->keyBy('code');

        $farms = Farm::query()
            ->with(['users' => fn ($query) => $query
                ->where('users.role', 'farmOwner')
                ->select('users.id', 'users.name', 'users.email')])
            ->withCount('payments')
            ->withSum(['payments as paid_amount_kes' => fn ($query) => $query
                ->where('status', 'paid')
                ->where('currency', 'KES')], 'amount')
            ->withCount(['payments as pending_payments_count' => fn ($query) => $query
                ->whereIn('status', ['pending', 'initiated'])])
            ->withCount(['payments as failed_payments_count' => fn ($query) => $query
                ->where('status', 'failed')])
            ->latest()
            ->get()
            ->map(function (Farm $farm) use ($planNames): array {
                $plan = $farm->subscription_plan
                    ? $planNames->get($farm->subscription_plan)
                    : null;

                $latestPayment = Payment::query()
                    ->where('farm_id', $farm->id)
                    ->latest()
                    ->first();

                return [
                    'farm_id' => (string) $farm->id,
                    'farm_name' => $farm->name,
                    'owner' => $farm->users->first() ? [
                        'name' => $farm->users->first()->name,
                        'email' => $farm->users->first()->email,
                    ] : null,
                    'assigned_plan_code' => $farm->subscription_plan,
                    'assigned_plan_name' => $plan?->name,
                    'assigned_plan_active' => $plan?->active,
                    'assignment_status' => $farm->subscription_plan ? 'assigned' : 'unassigned',
                    'payments_count' => (int) $farm->payments_count,
                    'paid_amount_kes' => (float) ($farm->paid_amount_kes ?? 0),
                    'pending_payments_count' => (int) $farm->pending_payments_count,
                    'failed_payments_count' => (int) $farm->failed_payments_count,
                    'latest_payment' => $latestPayment ? [
                        'amount' => (float) $latestPayment->amount,
                        'currency' => $latestPayment->currency,
                        'status' => $latestPayment->status,
                        'created_at' => $latestPayment->created_at?->toIso8601String(),
                        'paid_at' => $latestPayment->paid_at?->toIso8601String(),
                    ] : null,
                ];
            });

        return response()->json(['data' => [
            'generated_at' => now()->toIso8601String(),
            'plans' => $plans->map(fn (SubscriptionPlan $plan): array => [
                'id' => (string) $plan->id,
                'code' => $plan->code,
                'name' => $plan->name,
                'amount' => (float) $plan->amount,
                'currency' => $plan->currency,
                'active' => (bool) $plan->active,
            ]),
            'summary' => [
                'farms_total' => $farms->count(),
                'farms_with_plan' => $farms->where('assignment_status', 'assigned')->count(),
                'farms_without_plan' => $farms->where('assignment_status', 'unassigned')->count(),
                'active_plans' => $plans->where('active', true)->count(),
                'inactive_plans' => $plans->where('active', false)->count(),
                'pending_payments' => $farms->sum('pending_payments_count'),
                'failed_payments' => $farms->sum('failed_payments_count'),
                'paid_revenue_kes' => $farms->sum('paid_amount_kes'),
            ],
            'farms' => $farms,
        ]]);
    }

    public function farms(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $farms = Farm::query()->with(['users' => fn ($query) => $query
            ->where(function ($members) {
                $members->where('users.role', 'farmOwner')
                    ->orWhere(fn ($staff) => $staff->whereIn('users.role', ['farmManager', 'farmWorker'])->whereNull('users.crm_role'));
            })
            ->whereNull('users.crm_closed_at')
            ->orderBy('users.name')])
            ->orderBy('name')
            ->get(['id', 'name', 'location']);

        return response()->json(['data' => $farms->map(fn (Farm $farm): array => [
            'id' => (string) $farm->id,
            'name' => $farm->name,
            'location' => $farm->location,
            'members' => $farm->users->map(fn ($user): array => [
                'id' => (string) $user->id,
                'name' => $user->name,
                'email' => $user->email,
                'role' => $user->role,
            ])->values(),
        ])]);
    }

    public function farmDirectory(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);

        $filters = $request->validate([
            'search' => ['sometimes', 'string', 'max:255'],
            'account_type' => ['sometimes', 'nullable', Rule::in(['individual', 'corporate'])],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $farms = Farm::query()
            ->with(['users' => fn ($query) => $query
                ->where('users.role', 'farmOwner')
                ->select('users.id', 'users.name', 'users.email', 'users.phone')])
            ->withCount(['users', 'animals', 'cropPlots', 'customerOrders'])
            ->when(! empty($filters['account_type']), fn ($query) => $query->where('account_type', $filters['account_type']))
            ->when(! empty($filters['search']), function ($query) use ($filters): void {
                $term = trim($filters['search']);
                $query->where(function ($search) use ($term): void {
                    $search->where('name', 'like', "%{$term}%")
                        ->orWhere('location', 'like', "%{$term}%")
                        ->orWhere('organization_name', 'like', "%{$term}%")
                        ->orWhereHas('users', fn ($owners) => $owners
                            ->where('users.role', 'farmOwner')
                            ->where(function ($ownerSearch) use ($term): void {
                                $ownerSearch->where('name', 'like', "%{$term}%")
                                    ->orWhere('email', 'like', "%{$term}%");
                            }));
                });
            })
            ->orderByDesc('created_at')
            ->paginate($filters['per_page'] ?? 25);

        return response()->json([
            'data' => $farms->getCollection()->map(fn (Farm $farm): array => [
                'id' => (string) $farm->id,
                'name' => $farm->name,
                'location' => $farm->location,
                'account_type' => $farm->account_type,
                'organization_name' => $farm->organization_name,
                'farming_type' => $farm->farming_type,
                'production_types' => $farm->production_types ?? [],
                'subscription_plan' => $farm->subscription_plan,
                'registered_at' => $farm->created_at?->toIso8601String(),
                'owner' => $farm->users->first() ? [
                    'id' => (string) $farm->users->first()->id,
                    'name' => $farm->users->first()->name,
                    'email' => $farm->users->first()->email,
                    'phone' => $farm->users->first()->phone,
                ] : null,
                'activity' => [
                    'members' => (int) $farm->users_count,
                    'animals' => (int) $farm->animals_count,
                    'crop_plots' => (int) $farm->crop_plots_count,
                    'orders' => (int) $farm->customer_orders_count,
                ],
            ])->values(),
            'meta' => [
                'current_page' => $farms->currentPage(),
                'last_page' => $farms->lastPage(),
                'per_page' => $farms->perPage(),
                'total' => $farms->total(),
            ],
        ]);
    }

    public function veterinaryReporting(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);

        $filters = $request->validate([
            'search' => ['sometimes', 'string', 'max:255'],
            'county' => ['sometimes', 'string', 'max:100'],
            'provider_status' => ['sometimes', Rule::in(['all', 'pending', 'approved', 'rejected'])],
            'subscription' => ['sometimes', Rule::in(['all', 'active', 'expired', 'unpaid'])],
            'appointment_status' => ['sometimes', Rule::in(['all', 'pending', 'confirmed', 'declined', 'completed', 'cancelled'])],
            'from' => ['sometimes', 'date'],
            'to' => ['sometimes', 'date', 'after_or_equal:from'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $providersQuery = VeterinarianProfile::query()
            ->with(['user:id,name,email,phone', 'services' => fn ($query) => $query->orderBy('name')])
            ->withCount([
                'appointments',
                'appointments as completed_appointments_count' => fn ($query) => $query->where('status', 'completed'),
                'appointments as pending_appointments_count' => fn ($query) => $query->where('status', 'pending'),
                'appointments as confirmed_appointments_count' => fn ($query) => $query->where('status', 'confirmed'),
                'services',
                'payments as paid_subscriptions_count' => fn ($query) => $query->where('status', 'paid'),
            ])
            ->withSum(['payments as subscription_revenue_kes' => fn ($query) => $query
                ->where('status', 'paid')->where('currency', 'KES')], 'amount')
            ->when(! empty($filters['county']), fn ($query) => $query->where('county', $filters['county']))
            ->when(! empty($filters['provider_status']) && $filters['provider_status'] !== 'all', fn ($query) => $query->where('status', $filters['provider_status']))
            ->when(! empty($filters['subscription']) && $filters['subscription'] !== 'all', function ($query) use ($filters): void {
                if ($filters['subscription'] === 'active') {
                    $query->where('status', 'approved')->where('subscription_expires_at', '>', now());
                } elseif ($filters['subscription'] === 'expired') {
                    $query->whereNotNull('subscription_expires_at')->where('subscription_expires_at', '<=', now());
                } else {
                    $query->where(function ($subscriptionQuery): void {
                        $subscriptionQuery->whereNull('subscription_expires_at')
                            ->orWhereDoesntHave('payments', fn ($payments) => $payments->where('status', 'paid'));
                    });
                }
            })
            ->when(! empty($filters['search']), function ($query) use ($filters): void {
                $term = trim($filters['search']);
                $query->where(function ($search) use ($term): void {
                    $search->where('clinic_name', 'like', "%{$term}%")
                        ->orWhere('license_number', 'like', "%{$term}%")
                        ->orWhere('county', 'like', "%{$term}%")
                        ->orWhereHas('user', fn ($user) => $user
                            ->where('name', 'like', "%{$term}%")
                            ->orWhere('email', 'like', "%{$term}%")
                            ->orWhere('phone', 'like', "%{$term}%"));
                });
            })
            ->orderByDesc('created_at');

        $providers = $providersQuery->paginate($filters['per_page'] ?? 25, ['*'], 'provider_page');

        $appointmentsQuery = VeterinaryAppointment::query()
            ->with([
                'farm:id,name,location',
                'requester:id,name,phone',
                'veterinarian.user:id,name,email',
                'medicalRecord:id,veterinary_appointment_id',
            ])
            ->when(! empty($filters['appointment_status']) && $filters['appointment_status'] !== 'all', fn ($query) => $query->where('status', $filters['appointment_status']))
            ->when(! empty($filters['from']), fn ($query) => $query->whereDate('scheduled_at', '>=', $filters['from']))
            ->when(! empty($filters['to']), fn ($query) => $query->whereDate('scheduled_at', '<=', $filters['to']))
            ->when(! empty($filters['county']), fn ($query) => $query->whereHas('veterinarian', fn ($vet) => $vet->where('county', $filters['county'])))
            ->when(! empty($filters['search']), function ($query) use ($filters): void {
                $term = trim($filters['search']);
                $query->where(function ($search) use ($term): void {
                    $search->whereHas('farm', fn ($farm) => $farm->where('name', 'like', "%{$term}%"))
                        ->orWhereHas('requester', fn ($requester) => $requester
                            ->where('name', 'like', "%{$term}%")
                            ->orWhere('phone', 'like', "%{$term}%"))
                        ->orWhereHas('veterinarian', fn ($vet) => $vet
                            ->where('clinic_name', 'like', "%{$term}%")
                            ->orWhereHas('user', fn ($user) => $user->where('name', 'like', "%{$term}%")));
                });
            })
            ->orderByDesc('scheduled_at');

        $appointments = $appointmentsQuery->paginate($filters['per_page'] ?? 25, ['*'], 'appointment_page');

        $allAppointments = VeterinaryAppointment::query()
            ->when(! empty($filters['from']), fn ($query) => $query->whereDate('scheduled_at', '>=', $filters['from']))
            ->when(! empty($filters['to']), fn ($query) => $query->whereDate('scheduled_at', '<=', $filters['to']));

        $statusCounts = (clone $allAppointments)
            ->selectRaw('status, COUNT(*) as aggregate')
            ->groupBy('status')
            ->pluck('aggregate', 'status');

        $approved = VeterinarianProfile::query()->where('status', 'approved')->count();
        $activeSubscriptions = VeterinarianProfile::query()
            ->where('status', 'approved')
            ->where('subscription_expires_at', '>', now())
            ->count();

        return response()->json([
            'data' => [
                'generated_at' => now()->toIso8601String(),
                'summary' => [
                    'providers_total' => VeterinarianProfile::query()->count(),
                    'providers_pending' => VeterinarianProfile::query()->where('status', 'pending')->count(),
                    'providers_approved' => $approved,
                    'providers_rejected' => VeterinarianProfile::query()->where('status', 'rejected')->count(),
                    'subscriptions_active' => $activeSubscriptions,
                    'subscriptions_expired' => VeterinarianProfile::query()->whereNotNull('subscription_expires_at')->where('subscription_expires_at', '<=', now())->count(),
                    'appointments_total' => (clone $allAppointments)->count(),
                    'appointments_pending' => (int) ($statusCounts['pending'] ?? 0),
                    'appointments_confirmed' => (int) ($statusCounts['confirmed'] ?? 0),
                    'appointments_completed' => (int) ($statusCounts['completed'] ?? 0),
                    'appointments_declined' => (int) ($statusCounts['declined'] ?? 0),
                    'appointments_cancelled' => (int) ($statusCounts['cancelled'] ?? 0),
                    'subscription_revenue_kes' => (float) VeterinaryPayment::query()->where('status', 'paid')->where('currency', 'KES')->sum('amount'),
                ],
                'providers' => $providers->getCollection()->map(fn (VeterinarianProfile $profile): array => [
                    'id' => (string) $profile->id,
                    'reference' => $profile->reference,
                    'name' => $profile->user?->name,
                    'email' => $profile->user?->email,
                    'phone' => $profile->user?->phone,
                    'clinic_name' => $profile->clinic_name,
                    'license_number' => $profile->license_number,
                    'county' => $profile->county,
                    'specialization' => $profile->specialization,
                    'status' => $profile->status,
                    'subscription_paid_at' => $profile->subscription_paid_at?->toIso8601String(),
                    'subscription_expires_at' => $profile->subscription_expires_at?->toIso8601String(),
                    'subscription_active' => $profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(),
                    'appointments_count' => (int) $profile->appointments_count,
                    'completed_appointments_count' => (int) $profile->completed_appointments_count,
                    'pending_appointments_count' => (int) $profile->pending_appointments_count,
                    'confirmed_appointments_count' => (int) $profile->confirmed_appointments_count,
                    'services_count' => (int) $profile->services_count,
                    'paid_subscriptions_count' => (int) $profile->paid_subscriptions_count,
                    'subscription_revenue_kes' => (float) ($profile->subscription_revenue_kes ?? 0),
                    'services' => $profile->services->map(fn ($service): array => [
                        'name' => $service->name,
                        'price' => (float) $service->price,
                        'currency' => $service->currency,
                        'duration_minutes' => (int) $service->duration_minutes,
                        'active' => (bool) $service->active,
                    ])->values(),
                ])->values(),
                'providers_meta' => [
                    'current_page' => $providers->currentPage(),
                    'last_page' => $providers->lastPage(),
                    'total' => $providers->total(),
                ],
                'appointments' => $appointments->getCollection()->map(fn (VeterinaryAppointment $appointment): array => [
                    'id' => (string) $appointment->id,
                    'farm_name' => $appointment->farm?->name,
                    'farm_location' => $appointment->farm?->location,
                    'requester_name' => $appointment->requester?->name,
                    'requester_phone' => $appointment->requester?->phone,
                    'veterinarian_name' => $appointment->veterinarian?->user?->name,
                    'clinic_name' => $appointment->veterinarian?->clinic_name,
                    'county' => $appointment->veterinarian?->county,
                    'service_name' => $appointment->service_name_snapshot ?: $appointment->service_type,
                    'service_price' => $appointment->service_price_snapshot === null ? null : (float) $appointment->service_price_snapshot,
                    'service_currency' => $appointment->service_currency_snapshot,
                    'animal_type' => $appointment->animal_type,
                    'animal_name' => $appointment->animal_name,
                    'status' => $appointment->status,
                    'scheduled_at' => $appointment->scheduled_at?->toIso8601String(),
                    'completed_at' => $appointment->completed_at?->toIso8601String(),
                    'diagnosis' => $appointment->diagnosis,
                    'medical_record_id' => $appointment->medicalRecord?->id,
                ])->values(),
                'appointments_meta' => [
                    'current_page' => $appointments->currentPage(),
                    'last_page' => $appointments->lastPage(),
                    'total' => $appointments->total(),
                ],
                'counties' => VeterinarianProfile::query()->select('county')->distinct()->orderBy('county')->pluck('county')->filter()->values(),
            ],
        ]);
    }

    public function prospects(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'search' => ['sometimes', 'string', 'max:255'],
            'status' => ['sometimes', Rule::in(['new', 'contacted', 'qualified', 'converted', 'closed'])],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $items = FarmOwnerProspect::query()
            ->with('creator:id,name')
            ->when($request->filled('status'), fn ($query) => $query->where('status', $data['status']))
            ->when($request->filled('search'), function ($query) use ($data) {
                $term = trim($data['search']);
                $query->where(fn ($search) => $search->where('owner_name', 'like', "%{$term}%")
                    ->orWhere('farm_name', 'like', "%{$term}%")
                    ->orWhere('email', 'like', "%{$term}%")
                    ->orWhere('phone', 'like', "%{$term}%"));
            })
            ->latest()
            ->paginate($data['per_page'] ?? 25);

        return response()->json([
            'data' => $items->getCollection()->map(fn (FarmOwnerProspect $item): array => $this->prospectData($item)),
            'meta' => ['current_page' => $items->currentPage(), 'last_page' => $items->lastPage(), 'total' => $items->total()],
        ]);
    }

    public function storeProspect(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $this->validateProspect($request);
        $prospect = FarmOwnerProspect::create($data + ['created_by' => $request->user()->id]);

        return response()->json(['data' => $this->prospectData($prospect->load('creator:id,name'))], 201);
    }

    public function updateProspect(Request $request, FarmOwnerProspect $prospect): JsonResponse
    {
        $this->authorizeGlobal($request);
        $prospect->update($this->validateProspect($request, true));

        return response()->json(['data' => $this->prospectData($prospect->fresh('creator:id,name'))]);
    }

    public function deleteProspect(Request $request, FarmOwnerProspect $prospect): JsonResponse
    {
        $this->authorizeGlobal($request);
        $prospect->delete();

        return response()->json(null, 204);
    }

    public function templates(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);

        return response()->json(['data' => CrmNotificationTemplate::query()->latest()->get()]);
    }

    public function storeTemplate(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $template = CrmNotificationTemplate::create($this->validateTemplate($request) + [
            'created_by' => $request->user()->id,
        ]);

        return response()->json(['data' => $template], 201);
    }

    public function updateTemplate(Request $request, CrmNotificationTemplate $template): JsonResponse
    {
        $this->authorizeGlobal($request);
        $template->update($this->validateTemplate($request, true));

        return response()->json(['data' => $template->fresh()]);
    }

    public function deleteTemplate(Request $request, CrmNotificationTemplate $template): JsonResponse
    {
        $this->authorizeGlobal($request);
        $template->delete();

        return response()->json(null, 204);
    }

    private function authorizeGlobal(Request $request): void
    {
        abort_unless((bool) $request->user()->is_global_crm_admin, 403, 'Only the central CRM administrator can access this feature.');
    }

    private function validateProspect(Request $request, bool $partial = false): array
    {
        $required = $partial ? 'sometimes' : 'required';

        return $request->validate([
            'owner_name' => [$required, 'string', 'max:255'],
            'email' => ['sometimes', 'nullable', 'email', 'max:255'],
            'phone' => ['sometimes', 'nullable', 'string', 'max:30'],
            'farm_name' => [$required, 'string', 'max:255'],
            'status' => ['sometimes', Rule::in(['new', 'contacted', 'qualified', 'converted', 'closed'])],
            'notes' => ['sometimes', 'nullable', 'string', 'max:10000'],
        ]);
    }

    private function validateTemplate(Request $request, bool $partial = false): array
    {
        $required = $partial ? 'sometimes' : 'required';

        return $request->validate([
            'title' => [$required, 'string', 'max:160'],
            'message' => [$required, 'string', 'max:1000'],
            'active' => ['sometimes', 'boolean'],
        ]);
    }

    private function prospectData(FarmOwnerProspect $prospect): array
    {
        return [
            'id' => (string) $prospect->id,
            'owner_name' => $prospect->owner_name,
            'email' => $prospect->email,
            'phone' => $prospect->phone,
            'farm_name' => $prospect->farm_name,
            'status' => $prospect->status,
            'notes' => $prospect->notes,
            'created_by' => (string) $prospect->created_by,
            'creator_name' => $prospect->creator?->name,
            'created_at' => $prospect->created_at?->toIso8601String(),
            'updated_at' => $prospect->updated_at?->toIso8601String(),
        ];
    }
}
