<?php

namespace App\\Http\\Controllers\\Api\\V1;

use App\\Http\\Controllers\\Controller;
use App\\Http\\Resources\\FarmResource;
use App\\Models\\Farm;
use Illuminate\\Http\\JsonResponse;
use Illuminate\\Http\\Request;

class FarmOverviewController extends Controller
{
    public function show(Request $request, Farm $farm): JsonResponse
    {
        $user = $request->user();
        $membership = $user->farms()->where('farms.id', $farm->id)->first();
        abort_if($membership === null, 403, 'You do not have access to this farm.');
        abort_if($user->crm_closed_at !== null, 403, 'This account is inactive.');

        $permissions = $membership->pivot->permissions === null
            ? $this->defaultPermissions($user->role)
            : (is_array($membership->pivot->permissions)
                ? $membership->pivot->permissions
                : json_decode($membership->pivot->permissions, true) ?? []);

        $isOwner = in_array($user->role, ['farmOwner', 'superAdmin'], true);
        $canViewHerd = $isOwner || in_array('manageHerd', $permissions, true);
        $canViewCrops = $isOwner || in_array('manageCrops', $permissions, true);
        $canViewFeed = $isOwner || in_array('manageFeed', $permissions, true);
        $canViewTasks = $isOwner || in_array('viewTasks', $permissions, true)
            || in_array('manageTasks', $permissions, true);
        $canViewSales = $isOwner || in_array('viewSales', $permissions, true)
            || in_array('manageSales', $permissions, true);

        abort_unless(
            $canViewHerd || $canViewCrops || $canViewFeed || $canViewTasks || $canViewSales,
            403,
            'You do not have permission to view this farm overview.',
        );

        $activeCropCycles = fn () => $farm->cropCycles()
            ->whereIn('status', ['planned', 'planted', 'growing']);

        return response()->json([
            'farm' => new FarmResource($farm),
            'herd_count' => $canViewHerd
                ? $farm->animals()->where('status', 'active')->count()
                : null,
            'feed_stock' => $canViewFeed
                ? round((float) $farm->feedStocks()->sum('quantity'), 2)
                : null,
            'feed_unit' => $canViewFeed ? 'bags' : null,
            'crop_cycles_count' => $canViewCrops ? $farm->cropCycles()->count() : null,
            'active_crop_cycles' => $canViewCrops ? $activeCropCycles()->count() : null,
            'crop_area_acres' => $canViewCrops
                ? round((float) $activeCropCycles()->sum('area_acres'), 2)
                : null,
            'upcoming_harvest_count' => $canViewCrops
                ? $farm->cropCycles()
                    ->whereIn('status', ['planted', 'growing'])
                    ->whereNotNull('expected_harvest_date')
                    ->whereBetween('expected_harvest_date', [
                        now()->toDateString(),
                        now()->addDays(30)->toDateString(),
                    ])
                    ->count()
                : null,
            'tasks_due' => $canViewTasks
                ? $farm->tasks()
                    ->where('status', 'open')
                    ->whereNotNull('due_at')
                    ->where('due_at', '<=', now()->endOfDay())
                    ->count()
                : null,
            'sales_this_week' => $canViewSales
                ? $farm->customerOrders()
                    ->whereBetween('ordered_at', [now()->startOfWeek()->toDateString(), now()->endOfWeek()->toDateString()])
                    ->count()
                : null,
            'recent_activity' => [],
        ]);
    }

    private function defaultPermissions(string $role): array
    {
        return match ($role) {
            'farmOwner', 'superAdmin' => [
                'manageHerd', 'manageCrops', 'manageFeed', 'viewTasks', 'manageTasks',
                'viewSales', 'manageSales', 'viewReports', 'manageFinance',
            ],
            'farmManager' => [
                'manageHerd', 'manageCrops', 'manageBreeding', 'manageFeed',
                'viewSales', 'manageSales', 'viewTasks', 'manageTasks', 'viewReports',
            ],
            'farmWorker' => ['manageHerd', 'manageFeed', 'viewTasks'],
            'accountant' => ['manageFinance', 'viewSales', 'viewReports'],
            'salesMarketing' => ['viewSales', 'manageSales', 'viewReports'],
            'viewer' => ['viewReports'],
            default => [],
        };
    }
}
