<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Buyer;
use App\Models\CrmAuditLog;
use App\Models\CrmNotificationTemplate;
use App\Models\CustomerOrder;
use App\Models\Farm;
use App\Models\Payment;
use App\Models\SubscriptionPlan;
use App\Models\User;
use App\Models\FarmOwnerProspect;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Support\Facades\DB;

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
                    'plan_duration_days' => $plan?->duration_days,
                    'grace_period_days' => $plan?->grace_period_days,
                    'subscription_started_at' => $farm->subscription_started_at?->toIso8601String(),
                    'subscription_expires_at' => $farm->subscription_expires_at?->toIso8601String(),
                    'subscription_grace_ends_at' => $farm->subscription_grace_ends_at?->toIso8601String(),
                    'subscription_status' => $farm->subscription_expires_at === null
                        ? 'legacy'
                        : ($farm->subscription_expires_at->isFuture()
                            ? 'active'
                            : (($farm->subscription_grace_ends_at?->isFuture() ?? false) ? 'grace' : 'expired')),
                    'assignment_status' => $farm->subscription_plan ? 'assigned' : 'unassigned',
                    'payments_count' => (int) $farm->payments_count,
                    'paid_amount_kes' => (float) ($farm->paid_amount_kes ?? 0),
                    'pending_payments_count' => (int) $farm->pending_payments_count,
                    'failed_payments_count' => (int) $farm->failed_payments_count,
                    'latest_payment' => $latestPayment ? [
                        'amount' => (float) $latestPayment->amount,
                        'currency' => $latestPayment->currency,
                        'duration_days' => $latestPayment->duration_days,
                        'grace_period_days' => $latestPayment->grace_period_days,
                        'id' => (string) $latestPayment->id,
                        'status' => $latestPayment->status,
                        'merchant_request_id' => $latestPayment->merchant_request_id,
                        'checkout_request_id' => $latestPayment->checkout_request_id,
                        'mpesa_receipt' => $latestPayment->mpesa_receipt,
                        'result_description' => $latestPayment->result_description,
                        'phone' => $latestPayment->phone,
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
                'duration_days' => (int) $plan->duration_days,
                'grace_period_days' => (int) $plan->grace_period_days,
                'active' => (bool) $plan->active,
            ]),
            'summary' => [
                'farms_total' => $farms->count(),
                'farms_with_plan' => $farms->where('assignment_status', 'assigned')->count(),
                'farms_without_plan' => $farms->where('assignment_status', 'unassigned')->count(),
                'farms_subscription_active' => $farms->where('subscription_status', 'active')->count(),
                'farms_in_grace' => $farms->where('subscription_status', 'grace')->count(),
                'farms_expired' => $farms->where('subscription_status', 'expired')->count(),
                'legacy_subscription_records' => $farms->where('subscription_status', 'legacy')->count(),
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
                'subscription_expires_at' => $farm->subscription_expires_at?->toIso8601String(),
                'subscription_grace_ends_at' => $farm->subscription_grace_ends_at?->toIso8601String(),
                'verification_status' => $farm->verification_status ?? 'pending',
                'verification_note' => $farm->verification_note,
                'verification_reviewed_at' => $farm->verification_reviewed_at?->toIso8601String(),
                'account_status' => $farm->account_status ?? 'active',
                'account_status_reason' => $farm->account_status_reason,
                'account_status_changed_at' => $farm->account_status_changed_at?->toIso8601String(),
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

    public function farmAuditLogs(Request $request, Farm $farm): JsonResponse
    {
        $this->authorizeGlobal($request);

        $logs = CrmAuditLog::query()
            ->where('farm_id', $farm->id)
            ->with('user:id,name,email')
            ->latest()
            ->limit(min(max($request->integer('per_page', 30), 1), 100))
            ->get()
            ->map(fn (CrmAuditLog $log): array => [
                'id' => (string) $log->id,
                'actor' => $log->user?->name ?? $log->user?->email ?? 'Former administrator',
                'action' => $log->action,
                'module' => $log->module,
                'metadata' => $log->metadata ?? [],
                'created_at' => $log->created_at?->toIso8601String(),
            ]);

        return response()->json(['data' => $logs]);
    }

    public function mpesaCallbackEvents(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $filters = $request->validate([
            'outcome' => ['sometimes', Rule::in(['all', 'received', 'retryable_failure', 'rejected', 'manual_review', 'paid', 'settled_failed', 'unmatched', 'already_settled'])],
            'search' => ['sometimes', 'string', 'max:255'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $query = DB::table('mpesa_callback_events')
            ->when(($filters['outcome'] ?? 'all') !== 'all', fn ($builder) => $builder->where('outcome', $filters['outcome']))
            ->when(! empty($filters['search']), function ($builder) use ($filters): void {
                $term = trim($filters['search']);
                $builder->where(function ($search) use ($term): void {
                    $search->where('checkout_request_id', 'like', "%{$term}%")
                        ->orWhere('receipt_reference', 'like', "%{$term}%")
                        ->orWhere('event_type', 'like', "%{$term}%")
                        ->orWhere('message', 'like', "%{$term}%")
                        ->when(ctype_digit($term), fn ($numeric) => $numeric->orWhere('payment_id', (int) $term));
                });
            })
            ->orderByDesc('created_at');

        $events = $query->paginate($filters['per_page'] ?? 25);

        return response()->json(['data' => [
            'items' => $events->getCollection()->map(fn ($event): array => [
                'id' => (string) $event->id,
                'event_type' => $event->event_type,
                'outcome' => $event->outcome,
                'payment_type' => $event->payment_type,
                'payment_id' => $event->payment_id === null ? null : (string) $event->payment_id,
                'checkout_request_id' => $event->checkout_request_id,
                'provider_result_code' => $event->provider_result_code,
                'receipt_reference' => $event->receipt_reference,
                'message' => $event->message,
                'created_at' => $event->created_at,
            ])->values(),
            'meta' => [
                'current_page' => $events->currentPage(),
                'last_page' => $events->lastPage(),
                'per_page' => $events->perPage(),
                'total' => $events->total(),
            ],
            'summary' => [
                'received' => DB::table('mpesa_callback_events')->where('event_type', 'callback_received')->count(),
                'retryable_failures' => DB::table('mpesa_callback_events')->where('outcome', 'retryable_failure')->count(),
                'manual_review' => DB::table('mpesa_callback_events')->where('outcome', 'manual_review')->count(),
                'paid' => DB::table('mpesa_callback_events')->where('outcome', 'paid')->count(),
                'retryable_failures_last_15m' => DB::table('mpesa_callback_events')->where('outcome', 'retryable_failure')->where('created_at', '>=', now()->subMinutes(15))->count(),
                'retryable_failures_last_hour' => DB::table('mpesa_callback_events')->where('outcome', 'retryable_failure')->where('created_at', '>=', now()->subHour())->count(),
                'manual_review_last_hour' => DB::table('mpesa_callback_events')->where('outcome', 'manual_review')->where('created_at', '>=', now()->subHour())->count(),
                'rejected_last_hour' => DB::table('mpesa_callback_events')->where('outcome', 'rejected')->where('created_at', '>=', now()->subHour())->count(),
            ],
            'alerts' => $this->mpesaCallbackAlerts(),
        ]]);
    }

    /**
     * Internal, threshold-based operational alerts. These are advisory and never
     * alter payment state or trigger external notifications.
     */
    private function mpesaCallbackAlerts(): array
    {
        $now = now();
        $retryable15m = DB::table('mpesa_callback_events')
            ->where('outcome', 'retryable_failure')
            ->where('created_at', '>=', $now->copy()->subMinutes(15))
            ->count();
        $retryableHour = DB::table('mpesa_callback_events')
            ->where('outcome', 'retryable_failure')
            ->where('created_at', '>=', $now->copy()->subHour())
            ->count();
        $manualReviewHour = DB::table('mpesa_callback_events')
            ->where('outcome', 'manual_review')
            ->where('created_at', '>=', $now->copy()->subHour())
            ->count();
        $rejectedHour = DB::table('mpesa_callback_events')
            ->where('outcome', 'rejected')
            ->where('created_at', '>=', $now->copy()->subHour())
            ->count();

        $alerts = [];
        if ($retryable15m >= 5) {
            $alerts[] = [
                'code' => 'mpesa_verification_failures_spike',
                'severity' => 'critical',
                'title' => 'Safaricom verification failures are spiking',
                'message' => "{$retryable15m} verification failures were recorded in the last 15 minutes.",
                'count' => $retryable15m,
                'window' => '15 minutes',
                'recommended_action' => 'Check Safaricom API availability and credentials, then retry reconciliation for affected payments.',
            ];
        } elseif ($retryableHour >= 5) {
            $alerts[] = [
                'code' => 'mpesa_verification_failures_elevated',
                'severity' => 'warning',
                'title' => 'Elevated Safaricom verification failures',
                'message' => "{$retryableHour} verification failures were recorded in the last hour.",
                'count' => $retryableHour,
                'window' => '1 hour',
                'recommended_action' => 'Review callback events and provider connectivity before resolving pending payments.',
            ];
        }
        if ($manualReviewHour >= 1) {
            $alerts[] = [
                'code' => 'mpesa_receipt_manual_review',
                'severity' => 'critical',
                'title' => 'M-Pesa receipt exception requires review',
                'message' => "{$manualReviewHour} receipt collision or claim conflict event(s) were recorded in the last hour.",
                'count' => $manualReviewHour,
                'window' => '1 hour',
                'recommended_action' => 'Investigate the receipt reference and payment records. Do not manually mark either payment as paid.',
            ];
        }
        if ($rejectedHour >= 3) {
            $alerts[] = [
                'code' => 'mpesa_callback_verification_rejections',
                'severity' => 'warning',
                'title' => 'Repeated callback verification rejections',
                'message' => "{$rejectedHour} callback verification rejection(s) were recorded in the last hour.",
                'count' => $rejectedHour,
                'window' => '1 hour',
                'recommended_action' => 'Inspect rejected callback events and confirm callback/provider result consistency.',
            ];
        }

        return $alerts;
    }

    public function paymentReconciliationQueue(Request $request): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'status' => ['sometimes', Rule::in(['pending', 'initiated', 'failed', 'all'])],
            'search' => ['sometimes', 'string', 'max:255'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $query = Payment::query()
            ->with(['farm:id,name,account_status', 'user:id,name,email'])
            ->when(($data['status'] ?? 'pending') !== 'all', function ($builder) use ($data) {
                $status = $data['status'] ?? 'pending';
                $builder->whereIn('status', $status === 'pending' ? ['pending', 'initiated'] : [$status]);
            })
            ->when(! empty($data['search']), function ($builder) use ($data) {
                $term = trim($data['search']);
                $builder->where(function ($search) use ($term) {
                    $search->where('checkout_request_id', 'like', "%{$term}%")
                        ->orWhere('merchant_request_id', 'like', "%{$term}%")
                        ->when(ctype_digit($term), fn ($query) => $query->orWhere('id', (int) $term))
                        ->orWhere('mpesa_receipt', 'like', "%{$term}%")
                        ->orWhere('phone', 'like', "%{$term}%")
                        ->orWhereHas('farm', fn ($farm) => $farm->where('name', 'like', "%{$term}%"))
                        ->orWhereHas('user', fn ($user) => $user->where('name', 'like', "%{$term}%")->orWhere('email', 'like', "%{$term}%"));
                });
            })
            ->latest();

        $payments = $query->paginate($data['per_page'] ?? 25);
        $map = fn (Payment $payment): array => [
            'id' => (string) $payment->id,
            'farm_id' => (string) $payment->farm_id,
            'farm_name' => $payment->farm?->name ?? 'Unknown farm',
            'farm_account_status' => $payment->farm?->account_status ?? 'active',
            'payer_name' => $payment->user?->name,
            'payer_email' => $payment->user?->email,
            'phone' => $payment->phone,
            'plan_code' => $payment->plan_code,
            'amount' => (float) $payment->amount,
            'currency' => $payment->currency,
            'status' => $payment->status,
            'merchant_request_id' => $payment->merchant_request_id,
            'checkout_request_id' => $payment->checkout_request_id,
            'mpesa_receipt' => $payment->mpesa_receipt,
            'result_description' => $payment->result_description,
            'created_at' => $payment->created_at?->toIso8601String(),
            'age_minutes' => $payment->created_at ? max(0, (int) $payment->created_at->diffInMinutes(now())) : null,
            'age_bucket' => ! $payment->created_at ? 'unknown' : ($payment->created_at->lte(now()->subDay()) ? 'over_24h' : ($payment->created_at->lte(now()->subHour()) ? 'over_1h' : ($payment->created_at->lte(now()->subMinutes(15)) ? 'over_15m' : 'recent'))),
            'paid_at' => $payment->paid_at?->toIso8601String(),
        ];

        return response()->json(['data' => [
            'items' => $payments->getCollection()->map($map),
            'meta' => [
                'current_page' => $payments->currentPage(),
                'last_page' => $payments->lastPage(),
                'per_page' => $payments->perPage(),
                'total' => $payments->total(),
            ],
            'summary' => [
                'pending' => Payment::whereIn('status', ['pending', 'initiated'])->count(),
                'pending_over_15m' => Payment::whereIn('status', ['pending', 'initiated'])->where('created_at', '<=', now()->subMinutes(15))->count(),
                'pending_over_1h' => Payment::whereIn('status', ['pending', 'initiated'])->where('created_at', '<=', now()->subHour())->count(),
                'pending_over_24h' => Payment::whereIn('status', ['pending', 'initiated'])->where('created_at', '<=', now()->subDay())->count(),
                'failed' => Payment::where('status', 'failed')->count(),
                'paid' => Payment::where('status', 'paid')->count(),
            ],
            'generated_at' => now()->toIso8601String(),
        ]]);
    }

    public function resolvePendingPayment(Request $request, Payment $payment): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'resolution' => ['required', Rule::in(['confirmed_not_paid'])],
            'evidence_type' => ['required', Rule::in(['provider_rejection', 'provider_query'])],
            'evidence_reference' => ['required', 'string', 'min:3', 'max:255'],
            'notes' => ['required', 'string', 'min:10', 'max:2000'],
        ]);

        DB::transaction(function () use ($request, $payment, $data): void {
            $locked = Payment::query()->lockForUpdate()->findOrFail($payment->id);
            if (! in_array($locked->status, ['pending', 'initiated'], true)) {
                abort(409, 'Only pending or initiated payments can be resolved by this workflow.');
            }

            $previous = $locked->status;
            $locked->update([
                'status' => 'failed',
                'result_description' => 'Manually reconciled as not paid. Evidence: '.$data['evidence_reference'].'. '.$data['notes'],
            ]);

            CrmAuditLog::create([
                'farm_id' => $locked->farm_id,
                'user_id' => $request->user()->id,
                'action' => 'Pending payment reconciled as not paid',
                'module' => 'payment_reconciliation',
                'metadata' => [
                    'payment_id' => (string) $locked->id,
                    'from' => $previous,
                    'to' => 'failed',
                    'resolution' => $data['resolution'],
                    'evidence_type' => $data['evidence_type'],
                    'evidence_reference' => $data['evidence_reference'],
                    'notes' => $data['notes'],
                    'amount' => (string) $locked->amount,
                    'currency' => $locked->currency,
                    'checkout_request_id' => $locked->checkout_request_id,
                    'merchant_request_id' => $locked->merchant_request_id,
                ],
            ]);
        });

        return response()->json(['data' => [
            'payment_id' => (string) $payment->id,
            'status' => 'failed',
            'message' => 'Payment recorded as not paid. The supporting evidence is in the farm audit log.',
        ]]);
    }

    public function updateFarmVerification(Request $request, Farm $farm): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'status' => ['required', Rule::in(['pending', 'verified', 'rejected'])],
            'note' => ['nullable', 'string', 'max:1000', 'required_if:status,rejected'],
        ]);

        DB::transaction(function () use ($request, $farm, $data): void {
            $previous = $farm->verification_status ?? 'pending';
            $farm->forceFill([
                'verification_status' => $data['status'],
                'verification_note' => $data['note'] ?? null,
                'verification_reviewed_at' => now(),
                'verification_reviewed_by' => $request->user()->id,
            ])->save();

            CrmAuditLog::create([
                'farm_id' => $farm->id,
                'user_id' => $request->user()->id,
                'action' => 'Farm verification status changed',
                'module' => 'farm_verification',
                'metadata' => [
                    'from' => $previous,
                    'to' => $data['status'],
                    'note' => $data['note'] ?? null,
                ],
            ]);
        });

        return response()->json(['data' => $this->farmControlData($farm->fresh())]);
    }

    public function updateFarmAccountStatus(Request $request, Farm $farm): JsonResponse
    {
        $this->authorizeGlobal($request);
        $data = $request->validate([
            'status' => ['required', Rule::in(['active', 'suspended', 'restricted'])],
            'reason' => ['nullable', 'string', 'max:1000', 'required_if:status,suspended,restricted'],
        ]);

        if ($data['status'] !== 'active' && trim((string) ($data['reason'] ?? '')) === '') {
            return response()->json([
                'message' => 'A non-empty reason is required to restrict or suspend a farm.',
                'errors' => ['reason' => ['Provide a reason that contains at least one non-space character.']],
            ], 422);
        }

        DB::transaction(function () use ($request, $farm, $data): void {
            $lockedFarm = Farm::query()->lockForUpdate()->findOrFail($farm->id);
            $previous = $lockedFarm->account_status ?? 'active';
            $next = $data['status'];
            $reason = $next === 'active' ? null : trim((string) ($data['reason'] ?? ''));

            if ($previous === $next && ($lockedFarm->account_status_reason ?? null) === $reason) {
                return;
            }

            $lockedFarm->forceFill([
                'account_status' => $next,
                'account_status_reason' => $reason,
                'account_status_changed_at' => now(),
                'account_status_changed_by' => $request->user()->id,
            ])->save();

            $action = $next === 'active' && $previous !== 'active'
                ? 'Farm account reinstated'
                : ($previous === 'active' && $next !== 'active'
                    ? 'Farm account access restricted'
                    : 'Farm account status changed');

            CrmAuditLog::create([
                'farm_id' => $lockedFarm->id,
                'user_id' => $request->user()->id,
                'action' => $action,
                'module' => 'farm_account',
                'metadata' => [
                    'from' => $previous,
                    'to' => $next,
                    'reason' => $reason,
                ],
            ]);
        });

        return response()->json(['data' => $this->farmControlData($farm->fresh())]);
    }

    private function farmControlData(Farm $farm): array
    {
        return [
            'id' => (string) $farm->id,
            'verification_status' => $farm->verification_status,
            'verification_note' => $farm->verification_note,
            'verification_reviewed_at' => $farm->verification_reviewed_at?->toIso8601String(),
            'account_status' => $farm->account_status,
            'account_status_reason' => $farm->account_status_reason,
            'account_status_changed_at' => $farm->account_status_changed_at?->toIso8601String(),
        ];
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
