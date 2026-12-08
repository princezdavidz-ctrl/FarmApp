<?php

namespace App\Http\Middleware;

use App\Models\Farm;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureFarmAccountAccess
{
    public function handle(Request $request, Closure $next): Response
    {
        // Global CRM farm-control endpoints must remain available so administrators
        // can review and restore accounts that have been restricted or suspended.
        if ($request->is('api/v1/crm/admin/*')) {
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

        if ($farm === null) {
            return $next($request);
        }

        $status = $farm->account_status ?? 'active';
        $supportRoute = $request->is('api/v1/farms/*/support-conversation')
            || $request->is('api/v1/farms/*/support-conversation/*')
            || $request->is('api/v1/farms/*/support-presence');

        if ($status === 'suspended' && ! $supportRoute) {
            return response()->json([
                'message' => 'This farm account is suspended. Contact support for assistance.',
                'code' => 'farm_suspended',
                'account_status' => $status,
            ], 403);
        }

        if ($status === 'restricted') {
            $safeMethod = in_array($request->method(), ['GET', 'HEAD', 'OPTIONS'], true);
            $subscriptionRecoveryRoute = $request->is('api/v1/farms/*/subscription')
                || $request->is('api/v1/farms/*/subscription/payment')
                || $request->is('api/v1/farms/*/payments*');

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
