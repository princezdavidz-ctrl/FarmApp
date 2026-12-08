<?php

namespace App\\Http\\Controllers\\Api\\V1;

use App\\Http\\Controllers\\Controller;
use App\\Http\\Requests\\Farm\\UpdateFarmMemberRequest;
use App\\Http\\Resources\\FarmMemberResource;
use App\\Models\\Farm;
use App\\Models\\User;
use Illuminate\\Http\\JsonResponse;
use Illuminate\\Http\\Request;

class FarmMemberController extends Controller
{
    public function index(Request $request, Farm $farm): JsonResponse
    {
        $this->authorizeMember($request, $farm);

        return response()->json(['data' => FarmMemberResource::collection($farm->users)]);
    }

    public function update(UpdateFarmMemberRequest $request, Farm $farm, User $user): JsonResponse
    {
        $actorMembership = $this->authorizeManageMembers($request, $farm);
        $targetMembership = $farm->users()->where('users.id', $user->id)->first();

        if ($targetMembership === null || $targetMembership->role === 'farmOwner'
            || ($targetMembership->pivot->role ?? null) === 'farmOwner') {
            abort(404, 'Farm member not found.');
        }

        // A delegated manager may manage ordinary members, but cannot alter another
        // member who has the same member-management capability.
        $actorIsOwner = $this->isFarmOwner($request, $farm, $actorMembership);
        $actorPermissions = $this->effectivePermissions($actorMembership);
        $targetPermissions = $this->effectivePermissions($targetMembership);
        if (! $actorIsOwner && in_array('manageMembers', $targetPermissions, true)) {
            abort(403, 'Only the farm owner can change another farm manager or member administrator.');
        }

        $validated = $request->validated();
        $permissionsProvided = array_key_exists('permissions', $validated);
        $permissions = $validated['permissions'] ?? null;
        if (! $actorIsOwner && $permissionsProvided) {
            $requestedPermissions = $permissions ?? $this->defaultPermissions($targetMembership->role);
            $notDelegable = array_values(array_diff($requestedPermissions, $actorPermissions));
            abort_if($notDelegable !== [], 403,
                'You can only assign permissions that you already hold.');
        }

        if ($permissionsProvided) {
            $farm->users()->updateExistingPivot($user->id, [
                // SQL NULL intentionally restores role defaults; JSON "null" would not.
                'permissions' => $permissions === null ? null : json_encode(array_values(array_unique($permissions))),
            ]);
        }

        return response()->json(['data' => new FarmMemberResource($farm->users()->findOrFail($user->id))]);
    }

    public function destroy(Request $request, Farm $farm, User $user): JsonResponse
    {
        $actorMembership = $this->authorizeManageMembers($request, $farm);
        $targetMembership = $farm->users()->where('users.id', $user->id)->first();

        if ($targetMembership === null || $targetMembership->role === 'farmOwner'
            || ($targetMembership->pivot->role ?? null) === 'farmOwner') {
            abort(404, 'Farm member not found.');
        }

        if (! $this->isFarmOwner($request, $farm, $actorMembership)
            && in_array('manageMembers', $this->effectivePermissions($targetMembership), true)) {
            abort(403, 'Only the farm owner can remove another farm manager or member administrator.');
        }

        $farm->users()->detach($user->id);

        return response()->json(['message' => 'Farm member removed.']);
    }

    private function authorizeMember(Request $request, Farm $farm): object
    {
        $membership = $request->user()->farms()->where('farms.id', $farm->id)->first();

        if ($membership === null) {
            abort(403, 'You do not have access to this farm.');
        }

        return $membership;
    }

    private function authorizeManageMembers(Request $request, Farm $farm): object
    {
        $membership = $this->authorizeMember($request, $farm);
        if ($this->isFarmOwner($request, $farm, $membership)) {
            return $membership;
        }

        $user = $request->user();
        abort_if($user->crm_closed_at !== null, 403, 'This account is inactive.');
        abort_unless(in_array('manageMembers', $this->effectivePermissions($membership), true),
            403, 'You do not have permission to manage farm members.');

        return $membership;
    }

    private function isFarmOwner(Request $request, Farm $farm, object $membership): bool
    {
        return $request->user()->role === 'farmOwner'
            && ((int) $farm->created_by === (int) $request->user()->id
                || ($membership->pivot->role ?? null) === 'farmOwner');
    }

    private function effectivePermissions(object $membership): array
    {
        if ($membership->pivot->permissions !== null) {
            $decoded = json_decode($membership->pivot->permissions, true);
            return is_array($decoded) ? $decoded : [];
        }

        return $this->defaultPermissions($membership->role);
    }

    private function defaultPermissions(string $role): array
    {
        return match ($role) {
            'farmOwner' => [
                'viewDashboard', 'manageHerd', 'manageCrops', 'manageBreeding',
                'manageFeed', 'manageFinance', 'viewSales', 'manageSales',
                'viewTasks', 'manageTasks', 'viewReports', 'manageSettings',
                'manageMembers', 'managePolicies', 'linkFarmManager',
            ],
            'farmManager' => [
                'viewDashboard', 'manageHerd', 'manageCrops', 'manageBreeding',
                'manageFeed', 'viewSales', 'manageSales', 'viewTasks',
                'manageTasks', 'viewReports',
            ],
            'farmWorker' => ['viewDashboard', 'manageHerd', 'manageFeed', 'viewTasks'],
            'accountant' => ['viewDashboard', 'manageFinance', 'viewSales', 'viewReports'],
            'salesMarketing' => ['viewDashboard', 'viewSales', 'manageSales', 'viewReports'],
            'viewer' => ['viewDashboard', 'viewReports'],
            default => [],
        };
    }
}
