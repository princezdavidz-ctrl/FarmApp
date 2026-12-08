<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin \App\Models\Farm */
class FarmResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => (string) $this->id,
            'organization_id' => $this->organization_id === null ? null : (string) $this->organization_id,
            'name' => $this->name,
            'location' => $this->location,
            'account_type' => $this->account_type ?? 'individual',
            'organization_name' => $this->organization_name,
            'organization_registration_number' => $this->organization_registration_number,
            'organization_type' => $this->organization_type,
            'latitude' => $this->latitude === null ? null : (float) $this->latitude,
            'longitude' => $this->longitude === null ? null : (float) $this->longitude,
            'invite_code' => $this->invite_code,
            'mother_pig_count' => $this->mother_pig_count,
            'piglet_groups' => $this->piglet_groups ?? [],
            'pregnant_pig_count' => $this->pregnant_pig_count,
            'subscription_plan' => $this->subscription_plan,
            'subscription_started_at' => $this->subscription_started_at?->toIso8601String(),
            'subscription_expires_at' => $this->subscription_expires_at?->toIso8601String(),
            'subscription_grace_ends_at' => $this->subscription_grace_ends_at?->toIso8601String(),
            'farming_type' => $this->farming_type ?? 'mixed',
            'production_types' => $this->production_types ?? [],
            'verification_status' => $this->verification_status ?? 'pending',
            'account_status' => $this->account_status ?? 'active',
            'account_status_reason' => $this->account_status_reason,
        ];
    }
}
