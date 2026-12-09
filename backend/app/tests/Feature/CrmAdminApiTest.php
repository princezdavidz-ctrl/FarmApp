<?php

namespace Tests\Feature;

use App\Models\Farm;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CrmAdminApiTest extends TestCase
{
    use RefreshDatabase;

    public function test_central_admin_can_manage_farm_owner_prospects_and_notification_templates(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();

        $prospectId = $this->actingAs($admin, 'sanctum')
            ->postJson('/api/v1/crm/admin/prospects', [
                'owner_name' => 'Amina Otieno',
                'email' => 'amina@example.com',
                'phone' => '+254700123456',
                'farm_name' => 'Green Acres',
                'status' => 'new',
                'notes' => 'Interested in onboarding.',
            ])
            ->assertCreated()
            ->assertJsonPath('data.owner_name', 'Amina Otieno')
            ->assertJsonPath('data.farm_name', 'Green Acres')
            ->json('data.id');

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/prospects/{$prospectId}", ['status' => 'contacted'])
            ->assertOk()
            ->assertJsonPath('data.status', 'contacted');

        $templateId = $this->actingAs($admin, 'sanctum')
            ->postJson('/api/v1/crm/admin/notification-templates', [
                'title' => 'Welcome',
                'message' => 'Welcome to Farm App.',
                'active' => true,
            ])
            ->assertCreated()
            ->assertJsonPath('data.title', 'Welcome')
            ->json('data.id');

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/crm/admin/notification-templates')
            ->assertOk()
            ->assertJsonPath('data.0.id', $templateId);

        $this->actingAs($admin, 'sanctum')
            ->deleteJson("/api/v1/crm/admin/prospects/{$prospectId}")
            ->assertNoContent();

        $this->assertDatabaseMissing('farm_owner_prospects', ['id' => $prospectId]);
    }

    public function test_farm_admin_without_explicit_global_flag_cannot_access_global_crm_features(): void
    {
        $farmAdmin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);

        $this->actingAs($farmAdmin, 'sanctum')
            ->getJson('/api/v1/crm/admin/prospects')
            ->assertForbidden();

        $this->actingAs($farmAdmin, 'sanctum')
            ->postJson('/api/v1/crm/admin/notification-templates', [
                'title' => 'Welcome',
                'message' => 'Hello.',
            ])
            ->assertForbidden();
    }

    public function test_global_admin_can_broadcast_to_another_farm_and_read_history(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $owner = User::factory()->create(['role' => 'farmOwner']);
        $member = User::factory()->create(['role' => 'farmWorker']);
        $crmStaff = User::factory()->create(['role' => 'farmWorker', 'crm_role' => 'customer_support']);
        $farm = Farm::create(['name' => 'Remote Farm']);
        $farm->users()->attach([$owner->id, $member->id, $crmStaff->id]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/crm/admin/farms')
            ->assertOk()
            ->assertJsonPath('data.0.name', 'Remote Farm')
            ->assertJsonFragment(['id' => (string) $member->id, 'role' => 'farmWorker']);

        $this->actingAs($admin, 'sanctum')
            ->postJson('/api/v1/crm/notifications', [
                'farm_id' => $farm->id,
                'title' => 'Service update',
                'message' => 'Support hours changed.',
            ])
            ->assertCreated()
            ->assertJsonPath('data.recipient_count', 2);

        $this->assertDatabaseHas('farm_notifications', [
            'farm_id' => $farm->id,
            'recipient_id' => $member->id,
            'title' => 'Service update',
        ]);
        $this->assertDatabaseMissing('farm_notifications', [
            'farm_id' => $farm->id,
            'recipient_id' => $crmStaff->id,
            'title' => 'Service update',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson("/api/v1/crm/broadcasts?farm_id={$farm->id}")
            ->assertOk()
            ->assertJsonPath('data.0.title', 'Service update')
            ->assertJsonPath('data.0.recipient_count', 2);
    }

    public function test_global_admin_can_view_platform_wide_dashboard_metrics(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $owner = User::factory()->create(['role' => 'farmOwner']);
        $manager = User::factory()->create(['role' => 'farmManager']);
        $farm = Farm::create([
            'name' => 'Agricore Demo Farm',
            'account_type' => 'corporate',
            'location' => 'Nakuru',
        ]);
        $farm->users()->attach([$owner->id, $manager->id]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/crm/admin/overview')
            ->assertOk()
            ->assertJsonPath('data.farms.total', 1)
            ->assertJsonPath('data.farms.corporate', 1)
            ->assertJsonPath('data.users.farm_owners', 2)
            ->assertJsonPath('data.users.farm_managers', 1)
            ->assertJsonPath('data.marketplace.orders', 0)
            ->assertJsonPath('data.payments.pending', 0)
            ->assertJsonPath('data.farms.recent.0.name', 'Agricore Demo Farm')
            ->assertJsonPath('data.farms.recent.0.owner.name', $owner->name);
    }

    public function test_farm_admin_cannot_access_platform_wide_dashboard_metrics(): void
    {
        $farmAdmin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);

        $this->actingAs($farmAdmin, 'sanctum')
            ->getJson('/api/v1/crm/admin/overview')
            ->assertForbidden();
    }

    public function test_global_admin_can_view_platform_subscription_assignments(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $farm = Farm::create([
            'name' => 'Subscription Demo Farm',
            'account_type' => 'individual',
            'location' => 'Nakuru',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/crm/admin/subscriptions')
            ->assertOk()
            ->assertJsonPath('data.summary.farms_total', 1)
            ->assertJsonPath('data.summary.farms_with_plan', 0)
            ->assertJsonPath('data.summary.farms_without_plan', 1)
            ->assertJsonPath('data.farms.0.farm_id', (string) $farm->id)
            ->assertJsonPath('data.farms.0.assignment_status', 'unassigned')
            ->assertJsonPath('data.farms.0.paid_amount_kes', 0);
    }

    public function test_farm_admin_cannot_view_platform_subscription_assignments(): void
    {
        $farmAdmin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);

        $this->actingAs($farmAdmin, 'sanctum')
            ->getJson('/api/v1/crm/admin/subscriptions')
            ->assertForbidden();
    }
    public function test_global_admin_can_search_and_filter_the_farm_directory(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $owner = User::factory()->create(['role' => 'farmOwner']);
        $farm = Farm::create([
            'name' => 'Green Valley Farm',
            'location' => 'Nakuru',
            'account_type' => 'corporate',
            'organization_name' => 'Green Valley Ltd',
            'production_types' => ['poultry', 'dairy'],
        ]);
        $farm->users()->attach($owner->id);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/crm/admin/farm-directory?search=Nakuru&account_type=corporate')
            ->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.name', 'Green Valley Farm')
            ->assertJsonPath('data.0.account_type', 'corporate')
            ->assertJsonPath('data.0.owner.email', $owner->email)
            ->assertJsonPath('data.0.activity.members', 1)
            ->assertJsonPath('data.0.production_types.0', 'poultry');
    }

    public function test_farm_admin_cannot_access_global_farm_directory(): void
    {
        $farmAdmin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);

        $this->actingAs($farmAdmin, 'sanctum')
            ->getJson('/api/v1/crm/admin/farm-directory')
            ->assertForbidden();
    }

    public function test_global_admin_can_review_farm_verification_with_audit_history(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $farm = Farm::create(['name' => 'Verification Test Farm']);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/farms/{$farm->id}/verification", [
                'status' => 'verified',
                'note' => 'Registration documents reviewed.',
            ])
            ->assertOk()
            ->assertJsonPath('data.verification_status', 'verified');

        $this->assertDatabaseHas('farms', [
            'id' => $farm->id,
            'verification_status' => 'verified',
            'verification_reviewed_by' => $admin->id,
        ]);
        $this->assertDatabaseHas('crm_audit_logs', [
            'farm_id' => $farm->id,
            'user_id' => $admin->id,
            'module' => 'farm_verification',
            'action' => 'Farm verification status changed',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson("/api/v1/crm/admin/farms/{$farm->id}/audit-logs")
            ->assertOk()
            ->assertJsonPath('data.0.action', 'Farm verification status changed')
            ->assertJsonPath('data.0.actor', $admin->name);
    }

    public function test_global_admin_can_change_farm_account_status_with_required_reason(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $admin->forceFill(['is_global_crm_admin' => true])->save();
        $farm = Farm::create(['name' => 'Account Status Test Farm']);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/farms/{$farm->id}/account-status", [
                'status' => 'suspended',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['reason']);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/farms/{$farm->id}/account-status", [
                'status' => 'suspended',
                'reason' => 'Pending compliance review.',
            ])
            ->assertOk()
            ->assertJsonPath('data.account_status', 'suspended');

        $this->assertDatabaseHas('farms', [
            'id' => $farm->id,
            'account_status' => 'suspended',
            'account_status_reason' => 'Pending compliance review.',
            'account_status_changed_by' => $admin->id,
        ]);
        $this->assertDatabaseHas('crm_audit_logs', [
            'farm_id' => $farm->id,
            'user_id' => $admin->id,
            'module' => 'farm_account',
            'action' => 'Farm account status changed',
        ]);
    }

    public function test_farm_admin_cannot_change_global_farm_verification_or_account_status(): void
    {
        $admin = User::factory()->create(['role' => 'farmOwner', 'crm_role' => 'admin']);
        $farm = Farm::create(['name' => 'Protected Farm']);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/farms/{$farm->id}/verification", ['status' => 'verified'])
            ->assertForbidden();

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/crm/admin/farms/{$farm->id}/account-status", [
                'status' => 'suspended',
                'reason' => 'Not authorized.',
            ])
            ->assertForbidden();
    }

}
