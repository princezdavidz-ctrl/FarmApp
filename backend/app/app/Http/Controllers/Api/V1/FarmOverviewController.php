<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\FarmResource;
use App\Models\Farm;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class FarmOverviewController extends Controller
{
    public function show(Request $request, Farm $farm): JsonResponse
    {
        $membership = $request->user()->farms()->where('farms.id', $farm->id)->first();
        abort_if($membership === null, 403, 'You do not have access to this farm.');

        $user = $request->user();
        abort_if($user->crm_closed_at !== null, 403, 'This account is inactive.');
        if ($user->role !== 'farmOwner'
            && ! in_array($user->crm_role, ['admin', 'finance', 'customer_support'], true)) {
            $permissions = $membership->pivot->permissions === null
                ? ['viewDashboard']
                : json_decode($membership->pivot->permissions, true);
            abort_unless(in_array('viewDashboard', $permissions ?? [], true),
                403, 'You do not have permission to view the farm dashboard.');
        }

        return response()->json([
            'farm' => new FarmResource($farm),
            'herd_count' => $farm->animals()->where('status', 'active')->count(),
            'feed_stock' => round((float) $farm->feedStocks()->sum('quantity'), 2),
            'feed_unit' => 'bags',
            'crop_cycles_count' => $farm->cropCycles()->count(),
            'active_crop_cycles' => $farm->cropCycles()->whereIn('status', ['planned', 'planted', 'growing'])->count(),
            'crop_area_acres' => round((float) $farm->cropCycles()->whereIn('status', ['planned', 'planted', 'growing'])->sum('area_acres'), 2),
            'upcoming_harvest_count' => $farm->cropCycles()
                ->whereIn('status', ['planted', 'growing'])
                ->whereNotNull('expected_harvest_date')
                ->whereBetween('expected_harvest_date', [now()->toDateString(), now()->addDays(30)->toDateString()])
                ->count(),
            'tasks_due' => null,
            'sales_this_week' => null,
            'recent_activity' => [],
        ]);
    }
}
