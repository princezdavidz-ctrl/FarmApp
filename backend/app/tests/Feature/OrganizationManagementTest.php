<?php

namespace Tests\Feature;

use App\Models\Farm;
use App\Models\Organization;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class OrganizationManagementTest extends TestCase
{
    use RefreshDatabase;

    public function test_corporate_registration_creates_an_organization_and_owner_membership(): void
    {
        $response = $this->postJson('/api/v1/auth/register', [
            'name' => 'Corporate Owner',
            'email' => 'corporate-owner@example.com',
            'phone' => '+254711000001',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'role' => 'farmOwner',
            'farm_name' => 'Head Office Farm',
            'account_type' => 'corporate',
            'organization_name' => 'Green Horizon Cooperative',
            'organization_registration_number' => 'COOP/2026/001',
            'organization_type' => 'Cooperative',
        ])->assertOk();

        $farmId = $response->json('farms.0.id');
        $this->assertDatabaseHas('organizations', [
            'name' => 'Green Horizon Cooperative',
            'registration_number' => 'COOP/2026/001',
            'organization_type' => 'Cooperative',
        ]);
        $organization = Organization::where('name', 'Green Horizon Cooperative')->firstOrFail();

        $this->assertDatabaseHas('organization_user', [
            'organization_id' => $organization->id,
            'user_id' => $response->json('user.id'),
            'role' => 'owner',
        ]);
        $this->assertDatabaseHas('farms', [
            'id' => $farmId,
            'organization_id' => $organization->id,
            'account_type' => 'corporate',
        ]);
    }

    public function test_organization_owner_can_add_and_update_a_second_farm_location(): void
    {
        [$owner, $organization] = $this->createOrganization();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/organizations/{$organization->id}/farms", [
                'name' => 'Western Region Farm',
                'location' => 'Kisumu, Kenya',
                'farming_type' => 'crops',
                'production_types' => ['crop:Maize'],
            ])
            ->assertCreated()
            ->assertJsonPath('data.name', 'Western Region Farm')
            ->assertJsonPath('data.organization_id', (string) $organization->id);

        $farm = Farm::where('name', 'Western Region Farm')->firstOrFail();
        $this->assertDatabaseHas('farm_user', [
            'farm_id' => $farm->id,
            'user_id' => $owner->id,
            'role' => 'farmOwner',
        ]);

        $this->patchJson("/api/v1/organizations/{$organization->id}/farms/{$farm->id}", [
            'location' => 'Kisumu County, Kenya',
        ])->assertOk()->assertJsonPath('data.location', 'Kisumu County, Kenya');
    }

    public function test_organization_owner_can_add_member_with_scoped_farm_permissions(): void
    {
        [$owner, $organization, $farm] = $this->createOrganization();
        $member = User::factory()->create([
            'name' => 'Operations Manager',
            'email' => 'operations@example.com',
            'role' => 'farmWorker',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/organizations/{$organization->id}/members", [
                'email' => $member->email,
                'role' => 'manager',
                'permissions' => ['viewDashboard', 'manageTasks', 'viewTasks'],
            ])
            ->assertCreated()
            ->assertJsonPath('data.role', 'manager');

        $this->assertDatabaseHas('organization_user', [
            'organization_id' => $organization->id,
            'user_id' => $member->id,
            'role' => 'manager',
        ]);
        $this->assertDatabaseHas('farm_user', [
            'farm_id' => $farm->id,
            'user_id' => $member->id,
            'role' => 'farmManager',
        ]);

        $this->patchJson("/api/v1/organizations/{$organization->id}/members/{$member->id}", [
            'role' => 'member',
            'permissions' => ['viewDashboard'],
        ])->assertOk()->assertJsonPath('data.role', 'member');

        $this->assertDatabaseHas('farm_user', [
            'farm_id' => $farm->id,
            'user_id' => $member->id,
            'role' => 'farmWorker',
        ]);
    }


    public function test_buyer_accounts_cannot_be_added_as_corporate_farm_staff(): void
    {
        [$owner, $organization] = $this->createOrganization();
        $buyer = User::factory()->create([
            'email' => 'market-buyer@example.com',
            'role' => 'buyer',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/organizations/{$organization->id}/members", [
                'email' => $buyer->email,
                'role' => 'manager',
            ])
            ->assertUnprocessable();

        $this->assertDatabaseMissing('organization_user', [
            'organization_id' => $organization->id,
            'user_id' => $buyer->id,
        ]);
        $this->assertDatabaseMissing('farm_user', [
            'farm_id' => $organization->farms()->firstOrFail()->id,
            'user_id' => $buyer->id,
        ]);
    }

    public function test_non_members_cannot_access_an_organization(): void
    {
        [, $organization] = $this->createOrganization();
        $outsider = User::factory()->create(['role' => 'farmWorker']);

        $this->actingAs($outsider, 'sanctum')
            ->getJson("/api/v1/organizations/{$organization->id}")
            ->assertForbidden();
    }

    public function test_organization_owner_cannot_be_removed_from_organization(): void
    {
        [$owner, $organization] = $this->createOrganization();

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/organizations/{$organization->id}/members/{$owner->id}")
            ->assertUnprocessable();
    }

    /**
     * @return array{User, Organization, Farm}
     */
    private function createOrganization(): array
    {
        $owner = User::factory()->create(['role' => 'farmOwner']);
        $organization = Organization::create([
            'name' => 'Green Horizon Cooperative',
            'registration_number' => 'COOP/2026/001',
            'organization_type' => 'Cooperative',
            'created_by' => $owner->id,
        ]);
        $organization->users()->attach($owner->id, ['role' => 'owner']);
        $farm = $organization->farms()->create([
            'name' => 'Head Office Farm',
            'created_by' => $owner->id,
            'account_type' => 'corporate',
            'organization_name' => $organization->name,
            'organization_type' => $organization->organization_type,
        ]);
        $farm->users()->attach($owner->id, ['role' => 'farmOwner']);

        return [$owner, $organization, $farm];
    }
}
