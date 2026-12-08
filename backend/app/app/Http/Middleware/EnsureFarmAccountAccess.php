<?php

namespace App\Http\Middleware;

use App\Models\Farm;
use App\Models\User;
use Illuminate\Database\Eloquent\Model as EloquentModel;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureFarmAccountAccess
{
    public function handle(Request $request, Closure $next): Response
    {
        // Global CRM farm-control endpoints must remain available so administrators
        // can review and restore accounts that have been restricted or suspended.
        if ($request->is('api/v1/crm/admin/*')
            || ($request->user()?->is_global_crm_admin && $request->is('api/v1/crm/*'))) {
            return $next($request);
        }

        if ($request->is('api/v1/farm-join-requests') && $request->filled('invite_code')) {
            $joinTarget = Farm::query()
                ->where('invite_code', $request->input('invite_code'))
                ->first();

            if ($joinTarget !== null && ($joinTarget->account_status ?? 'active') !== 'active') {
                return response()->json([
                    'message' => 'This farm is not accepting new members while its account access is restricted.',
                    'code' => 'farm_not_accepting_members',
                ], 403);
            }
        }

        $routeFarm = $request->route('farm');
        $farm = $routeFarm instanceof Farm
            ? $routeFarm
            : (is_numeric($routeFarm) ? Farm::query()->find($routeFarm) : null);

        // CRM endpoints often carry farm context in a query/body field or through
        // a bound record (customer, support conversation, policy, etc.) instead
        // of a /farms/{farm} route segment.
        if ($farm === null) {
            foreach ($request->route()->parameters() as $parameter) {
                if ($parameter instanceof Farm) {
                    $farm = $parameter;
                    break;
                }

                if ($parameter instanceof EloquentModel && $parameter->getAttribute('farm_id') !== null) {
                    $farm = Farm::query()->find($parameter->getAttribute('farm_id'));
                    if ($farm !== null) break;
                }

                if ($parameter instanceof User) {
                    $sharedFarmId = $parameter->farms()
                        ->whereIn('farms.id', $request->user()->farms()->select('farms.id'))
                        ->value('farms.id');
                    if ($sharedFarmId !== null) {
                        $farm = Farm::query()->find($sharedFarmId);
                        if ($farm !== null) break;
                    }
                }
            }
        }

        if ($farm === null) {
            $farmId = $request->input('farm_id', $request->query('farm_id'));
            if (is_numeric($farmId)) {
                $farm = Farm::query()->find($farmId);
            }
        }

        if ($farm === null) {
            return $next($request);
        }

        $status = $farm->account_status ?? 'active';
        $supportRoute = $request->is('api/v1/farms/*/support-conversation')
            || $request->is('api/v1/farms/*/support-conversation/*')
            || $request->is('api/v1/farms/*/support-presence');

        $subscriptionRecoveryRoute = $request->is('api/v1/farms/*/subscription')
            || $request->is('api/v1/farms/*/subscription/payment')
            || $request->is('api/v1/farms/*/payments*');

        if ($status === 'suspended' && ! $supportRoute && ! $subscriptionRecoveryRoute) {
            return response()->json([
                'message' => 'This farm account is suspended. Contact support or review subscription options for assistance.',
                'code' => 'farm_suspended',
                'account_status' => $status,
            ], 403);
        }

        $safeMethod = in_array($request->method(), ['GET', 'HEAD', 'OPTIONS'], true);
        $subscriptionGraceEnded = $farm->subscription_grace_ends_at !== null
            && now()->greaterThan($farm->subscription_grace_ends_at);

        // Subscription expiry is a billing state, not an administrative account
        // suspension. Keep reads, support and payment recovery available.
        if ($status === 'active' && $subscriptionGraceEnded
            && ! $safeMethod && ! $supportRoute && ! $subscriptionRecoveryRoute) {
            return response()->json([
                'message' => 'The farm subscription has expired beyond its grace period. Renew the subscription to resume changes.',
                'code' => 'farm_subscription_expired',
                'subscription_expires_at' => $farm->subscription_expires_at?->toIso8601String(),
                'subscription_grace_ends_at' => $farm->subscription_grace_ends_at?->toIso8601String(),
            ], 402);
        }

        if ($status === 'restricted') {

            if (! $safeMethod && ! $supportRoute && ! $subscriptionRecoveryRoute) {
                return response()->json([
                    'message' => 'This farm account has restricted access. Read-only access remains available; contact support or review subscription options for assistance.',
                    'code' => 'farm_restricted',
                    'account_status' => $status,
                ], 403);
            }
        }

        return $next($request);
    }
}
