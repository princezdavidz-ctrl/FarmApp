<?php

namespace App\Http\Resources\Health;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin \App\Models\HealthRecord */
class HealthRecordResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => (string) $this->id,
            'farm_id' => (string) $this->farm_id,
            'animal_id' => (string) $this->animal_id,
            'veterinary_appointment_id' => $this->veterinary_appointment_id === null ? null : (string) $this->veterinary_appointment_id,
            'pig_id' => $this->animal?->tag ?? (string) $this->animal_id,
            'type' => $this->type,
            'status' => $this->status,
            'rfid' => $this->rfid,
            'symptoms' => $this->symptoms ?? [],
            'diagnosis' => $this->diagnosis,
            'medication' => $this->medication,
            'dosage' => $this->dosage,
            'veterinarian' => $this->veterinarian,
            'visit_date' => $this->visit_date?->toIso8601String(),
            'next_checkup_date' => $this->next_checkup_date?->toIso8601String(),
            'notes' => $this->notes,
            'attachment_urls' => $this->attachment_urls ?? [],
            'attachments' => $this->whenLoaded('attachments', fn () => $this->attachments->map(fn ($attachment): array => [
                'id' => (string) $attachment->id,
                'appointment_id' => (string) $attachment->veterinary_appointment_id,
                'original_name' => $attachment->original_name,
                'mime_type' => $attachment->mime_type,
                'size_bytes' => $attachment->size_bytes,
                'category' => $attachment->category,
                'description' => $attachment->description,
                'created_at' => $attachment->created_at?->toIso8601String(),
                'preview_endpoint' => '/api/v1/veterinary-appointments/'.$attachment->veterinary_appointment_id.'/attachments/'.$attachment->id.'/preview',
                'download_endpoint' => '/api/v1/veterinary-appointments/'.$attachment->veterinary_appointment_id.'/attachments/'.$attachment->id.'/download',
            ])->values()),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
