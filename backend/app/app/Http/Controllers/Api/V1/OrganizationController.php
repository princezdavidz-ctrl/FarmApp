<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\FarmResource;
use App\Models\Farm;
use App\Models\Organization;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class OrganizationController extends Controller
{
    private const PERMISSIONS = [
        'viewDashboard',
        'manageHerd',
        'manageBreeding',
        'manageFeed',
        'viewSales',
        'manageSales',
        'viewTasks',
        'manageTasks',
        'viewReports',
        'manageSettings',
        'manageMembers',
        'managePolicies',
        'linkFarmManager',
    ];

    public function index(Request $request): JsonResponse
    {
        $organizations = $request->user()->organizations()
            ->withCount('farms')
            ->orderBy('organizations.name')
            ->get();

        return response()->json(['data' => $organizations->map(
            fn (Organization $organization) => $this->summary($organization)
        )]);
    }

    public function show(Request $request, Organization $organization): JsonResponse
    {
        $this->authorizeMember($request, $organization);
        $organization->load([
            'farms' => fn ($query) => $query->orderBy('name'),
            'users' => fn ($query) => $query->orderBy('name'),
        ])->loadCount(['farms', 'users']);

        return response()->json([
            'data' => [
                ...$this->summary($organization),
                'registration_number' => $organization->registration_number,
                'organization_type' => $organization->organization_type,
                'farms' => FarmResource::collection($organization->farms),
                'members_count' => $organization->users_count,
                'members' => $organization->users->map(fn (User $user) => $this->memberData($user))->values(),
            ],
        ]);
    }

    public function storeFarm(Request $request, Organization $organization): JsonResponse
    {
        $this->authorizeManager($request, $organization);
        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'location' => ['nullable', 'string', 'max:255'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90', 'required_with:longitude'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180', 'required_with:latitude'],
            'farming_type' => ['sometimes', 'string', Rule::in(['crops', 'livestock', 'mixed'])],
            'production_types' => ['sometimes', 'array', 'max:20'],
            'production_types.*' => ['required', 'string', 'max:100'],
        ]);

        $farm = DB::transaction(function () use ($request, $organization, $data): Farm {
            $farm = $organization->farms()->create([
                ...$data,
                'created_by' => $request->user()->id,
                'account_type' => 'corporate',
                'organization_name' => $organization->name,
                'organization_registration_number' => $organization->registration_number,
                'organization_type' => $organization->organization_type,
            ]);

            $farm->users()->syncWithoutDetaching([
                $request->user()->id => ['role' => 'farmOwner'],
            ]);

            return $farm;
        });

        return response()->json(['data' => new FarmResource($farm)], 201);
    }

    public function updateFarm(Request $request, Organization $organization, Farm $farm): JsonResponse
    {
        $this->authorizeManager($request, $organization);
        abort_unless((int) $farm->organization_id === (int) $organization->id, 404);

        $farm->update($request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:255'],
            'location' => ['sometimes', 'nullable', 'string', 'max:255'],
            'latitude' => ['sometimes', 'nullable', 'numeric', 'between:-90,90', 'required_with:longitude'],
            'longitude' => ['sometimes', 'nullable', 'numeric', 'between:-180,180', 'required_with:latitude'],
            'farming_type' => ['sometimes', 'string', Rule::in(['crops', 'livestock', 'mixed'])],
            'production_types' => ['sometimes', 'array', 'max:20'],
            'production_types.*' => ['required', 'string', 'max:100'],
        ]));

        return response()->json(['data' => new FarmResource($farm->fresh())]);
    }

    public function addMember(Request $request, Organization $organization): JsonResponse
    {
        $this->authorizeManager($request, $organization);
        $data = $request->validate([
            'email' => ['required', 'email', 'max:255', 'exists:users,email'],
            'role' => ['required', Rule::in(['admin', 'manager', 'member'])],
            'permissions' => ['sometimes', 'array', 'max:'.count(self::PERMISSIONS)],
            'permissions.*' => ['string', Rule::in(self::PERMISSIONS)],
        ]);

        $user = User::where('email', $data['email'])->firstOrFail();
        abort_unless(in_array($user->role, ['farmManager', 'farmWorker'], true), 422,
            'Only accounts registered as farm managers or farm workers can be added to an organization team.');
        abort_if($user->id === $organization->created_by, 422, 'The organization owner already has owner access.');
        abort_if($organization->users()->whereKey($user->id)->exists(), 409, 'This user is already in the organization.');

        DB::transaction(function () use ($organization, $user, $data): void {
            $organization->users()->attach($user->id, [
                'role' => $data['role'],
                'permissions' => isset($data['permissions'])
                    ? json_encode(array_values(array_unique($data['permissions'])))
                    : null,
            ]);

            $farmRole = $data['role'] === 'member' ? 'farmWorker' : 'farmManager';
            foreach ($organization->farms()->get() as $farm) {
                $farm->users()->syncWithoutDetaching([
                    $user->id => [
                        'role' => $farmRole,
                        'permissions' => isset($data['permissions'])
                            ? json_encode(array_values(array_unique($data['permissions'])))
                            : null,
                    ],
                ]);
            }
        });

        return response()->json([
            'message' => 'Organization member added.',
            'data' => $this->memberData($organization->users()->whereKey($user->id)->firstOrFail()),
        ], 201);
    }

    public function updateMember(Request $request, Organization $organization, User $user): JsonResponse
    {
        $this->authorizeOwner($request, $organization);
        abort_unless($organization->users()->whereKey($user->id)->exists(), 404);
        abort_if($user->id === $organization->created_by, 422, 'The organization owner role cannot be changed.');

        $data = $request->validate([
            'role' => ['sometimes', 'required', Rule::in(['admin', 'manager', 'member'])],
            'permissions' => ['sometimes', 'nullable', 'array', 'max:'.count(self::PERMISSIONS)],
            'permissions.*' => ['string', Rule::in(self::PERMISSIONS)],
        ]);

        $organization->users()->updateExistingPivot($user->id, [
            'role' => $data['role'] ?? $organization->users()->whereKey($user->id)->first()->pivot->role,
            'permissions' => array_key_exists('permissions', $data)
                ? ($data['permissions'] === null ? null : json_encode(array_values(array_unique($data['permissions']))))
                : $organization->users()->whereKey($user->id)->first()->pivot->permissions,
        ]);

        $membership = $organization->users()->whereKey($user->id)->firstOrFail();
        $farmRole = $membership->pivot->role === 'member' ? 'farmWorker' : 'farmManager';
        foreach ($organization->farms()->get() as $farm) {
            if ($farm->users()->whereKey($user->id)->exists()) {
                $farm->users()->updateExistingPivot($user->id, [
                    'role' => $farmRole,
                    'permissions' => $membership->pivot->permissions,
                ]);
            } else {
                $farm->users()->attach($user->id, [
                    'role' => $farmRole,
                    'permissions' => $membership->pivot->permissions,
                ]);
            }
        }

        return response()->json(['data' => $this->memberData($membership)]);
    }

    public function removeMember(Request $request, Organization $organization, User $user): JsonResponse
    {
        $this->authorizeOwner($request, $organization);
        abort_unless($organization->users()->whereKey($user->id)->exists(), 404);
        abort_if($user->id === $organization->created_by, 422, 'The organization owner cannot be removed.');

        DB::transaction(function () use ($organization, $user): void {
            foreach ($organization->farms()->get() as $farm) {
                $farm->users()->detach($user->id);
            }
            $organization->users()->detach($user->id);
        });

        return response()->json(['message' => 'Organization member removed from all organization farms.']);
    }

    private function authorizeMember(Request $request, Organization $organization): void
    {
        abort_unless($organization->users()->whereKey($request->user()->id)->exists(), 403,
            'You do not have access to this organization.');
    }

    private function authorizeManager(Request $request, Organization $organization): void
    {
        $membership = $organization->users()->whereKey($request->user()->id)->first();
        abort_unless($membership && in_array($membership->pivot->role, ['owner', 'admin', 'manager'], true), 403,
            'You do not have permission to manage organization farms.');
    }

    private function authorizeOwner(Request $request, Organization $organization): void
    {
        $membership = $organization->users()->whereKey($request->user()->id)->first();
        abort_unless($membership && $membership->pivot->role === 'owner', 403,
            'Only the organization owner can manage organization membership.');
    }

    private function summary(Organization $organization): array
    {
        return [
            'id' => (string) $organization->id,
            'name' => $organization->name,
            'organization_type' => $organization->organization_type,
            'registration_number' => $organization->registration_number,
            'farms_count' => $organization->farms_count ?? $organization->farms()->count(),
            'role' => $organization->pivot?->role ?? null,
        ];
    }

    private function memberData(User $user): array
    {
        return [
            'id' => (string) $user->id,
            'name' => $user->name,
            'email' => $user->email,
            'role' => $user->pivot->role,
            'permissions' => $user->pivot->permissions === null
                ? null
                : json_decode($user->pivot->permissions, true),
        ];
    }
}
