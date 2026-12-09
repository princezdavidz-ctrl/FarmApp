<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Farm;
use App\Models\VeterinaryAppointment;
use App\Models\VeterinaryAppointmentAttachment;
use App\Models\VeterinaryAttachmentAudit;
use App\Models\VeterinarianProfile;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

class VeterinaryAttachmentController extends Controller
{
    private const ALLOWED_MIME_TYPES = [
        'application/pdf' => 'pdf',
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
    ];

    public function index(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        $this->authorizeAppointment($request, $veterinaryAppointment);

        $items = VeterinaryAppointmentAttachment::query()
            ->where('veterinary_appointment_id', $veterinaryAppointment->id)
            ->with('uploader:id,name')
            ->latest()
            ->paginate(30);

        return response()->json([
            'data' => $items->getCollection()->map(fn (VeterinaryAppointmentAttachment $item): array => $this->attachmentData($item))->values(),
            'meta' => ['current_page' => $items->currentPage(), 'last_page' => $items->lastPage()],
        ]);
    }

    public function store(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        $this->authorizeAppointment($request, $veterinaryAppointment, write: true);
        abort_unless(! in_array($veterinaryAppointment->status, ['declined', 'cancelled'], true), 409, 'Attachments cannot be added to a declined or cancelled appointment.');

        $data = $request->validate([
            'file' => ['required', 'file', 'max:10240', 'mimes:pdf,jpg,jpeg,png,webp'],
            'category' => ['nullable', Rule::in(['consultation', 'lab_result', 'prescription', 'imaging', 'consent', 'other'])],
            'description' => ['nullable', 'string', 'max:500'],
        ]);

        $file = $data['file'];
        $mimeType = (string) $file->getMimeType();
        abort_unless(isset(self::ALLOWED_MIME_TYPES[$mimeType]), 422, 'Only PDF, JPEG, PNG and WebP documents are accepted.');
        $realPath = $file->getRealPath();
        abort_unless(is_string($realPath) && is_file($realPath), 422, 'The uploaded file could not be read.');
        $checksum = hash_file('sha256', $realPath);
        abort_unless(is_string($checksum), 500, 'The uploaded file could not be verified.');

        $disk = (string) config('filesystems.veterinary_attachments_disk', 'local');
        abort_unless(in_array($disk, ['local', 's3'], true), 500, 'Veterinary attachments must use a private storage disk.');
        $directory = 'veterinary/attachments/'.$veterinaryAppointment->farm_id.'/'.$veterinaryAppointment->id;
        $storagePath = $directory.'/'.Str::uuid().'.'.self::ALLOWED_MIME_TYPES[$mimeType];
        $stored = Storage::disk($disk)->putFileAs($directory, $file, basename($storagePath));
        abort_unless($stored !== false, 500, 'The attachment could not be stored. Please try again.');

        try {
            $attachment = DB::transaction(function () use ($request, $veterinaryAppointment, $file, $mimeType, $disk, $storagePath, $checksum, $data): VeterinaryAppointmentAttachment {
                $lockedAppointment = VeterinaryAppointment::query()->lockForUpdate()->findOrFail($veterinaryAppointment->id);
                $record = $lockedAppointment->medicalRecord()->first();

                $attachment = VeterinaryAppointmentAttachment::create([
                    'farm_id' => $lockedAppointment->farm_id,
                    'veterinary_appointment_id' => $lockedAppointment->id,
                    'health_record_id' => $record?->id,
                    'uploaded_by' => $request->user()->id,
                    'disk' => $disk,
                    'storage_path' => $storagePath,
                    'original_name' => Str::limit(preg_replace('/[\\x00-\\x1F\\x7F]/u', '_', basename($file->getClientOriginalName())) ?? 'attachment', 255, ''),
                    'mime_type' => $mimeType,
                    'size_bytes' => (int) $file->getSize(),
                    'sha256' => $checksum,
                    'category' => $data['category'] ?? 'consultation',
                    'description' => $data['description'] ?? null,
                ]);

                $this->audit($lockedAppointment, $attachment, $request, 'uploaded', [
                    'original_name' => $attachment->original_name,
                    'mime_type' => $attachment->mime_type,
                    'size_bytes' => $attachment->size_bytes,
                    'category' => $attachment->category,
                ]);

                return $attachment->load('uploader:id,name');
            });
        } catch (\Throwable $exception) {
            Storage::disk($disk)->delete($storagePath);
            throw $exception;
        }

        return response()->json(['data' => $this->attachmentData($attachment)], 201);
    }

    public function preview(Request $request, VeterinaryAppointment $veterinaryAppointment, VeterinaryAppointmentAttachment $attachment)
    {
        $this->assertAttachmentBelongsToAppointment($veterinaryAppointment, $attachment);
        $this->authorizeAppointment($request, $veterinaryAppointment);
        $this->audit($veterinaryAppointment, $attachment, $request, 'previewed', ['original_name' => $attachment->original_name]);

        return Storage::disk($attachment->disk)->response($attachment->storage_path, $attachment->original_name, [
            'Content-Type' => $attachment->mime_type,
            'Cache-Control' => 'private, no-store, max-age=0',
            'Pragma' => 'no-cache',
            'X-Content-Type-Options' => 'nosniff',
            'Content-Security-Policy' => "default-src 'none'; sandbox",
        ], 'inline');
    }

    public function download(Request $request, VeterinaryAppointment $veterinaryAppointment, VeterinaryAppointmentAttachment $attachment)
    {
        $this->assertAttachmentBelongsToAppointment($veterinaryAppointment, $attachment);
        $this->authorizeAppointment($request, $veterinaryAppointment);
        $this->audit($veterinaryAppointment, $attachment, $request, 'downloaded', ['original_name' => $attachment->original_name]);

        return Storage::disk($attachment->disk)->download($attachment->storage_path, $attachment->original_name, [
            'Content-Type' => $attachment->mime_type,
            'Cache-Control' => 'private, no-store, max-age=0',
            'X-Content-Type-Options' => 'nosniff',
        ]);
    }

    public function destroy(Request $request, VeterinaryAppointment $veterinaryAppointment, VeterinaryAppointmentAttachment $attachment): JsonResponse
    {
        $this->assertAttachmentBelongsToAppointment($veterinaryAppointment, $attachment);
        $this->authorizeAppointment($request, $veterinaryAppointment, write: true);

        $storage = DB::transaction(function () use ($request, $veterinaryAppointment, $attachment): array {
            $locked = VeterinaryAppointmentAttachment::query()->lockForUpdate()->findOrFail($attachment->id);
            $this->audit($veterinaryAppointment, $locked, $request, 'deleted', [
                'original_name' => $locked->original_name,
                'mime_type' => $locked->mime_type,
                'size_bytes' => $locked->size_bytes,
            ]);
            $path = ['disk' => $locked->disk, 'storage_path' => $locked->storage_path];
            $locked->delete();
            return $path;
        });
        Storage::disk($storage['disk'])->delete($storage['storage_path']);

        return response()->json(null, 204);
    }

    public function auditHistory(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        $this->authorizeAppointment($request, $veterinaryAppointment);

        $events = VeterinaryAttachmentAudit::query()
            ->where('veterinary_appointment_id', $veterinaryAppointment->id)
            ->with(['actor:id,name'])
            ->latest()
            ->paginate(50);

        return response()->json([
            'data' => $events->getCollection()->map(fn (VeterinaryAttachmentAudit $event): array => [
                'id' => (string) $event->id,
                'attachment_id' => $event->attachment_id === null ? null : (string) $event->attachment_id,
                'actor_name' => $event->actor?->name ?? 'Former user',
                'action' => $event->action,
                'metadata' => $event->metadata ?? [],
                'created_at' => $event->created_at?->toIso8601String(),
            ])->values(),
            'meta' => ['current_page' => $events->currentPage(), 'last_page' => $events->lastPage()],
        ]);
    }

    private function authorizeAppointment(Request $request, VeterinaryAppointment $appointment, bool $write = false): void
    {
        $user = $request->user();
        $profile = $user->veterinarianProfile()->first();

        if ($profile && (int) $profile->id === (int) $appointment->veterinarian_profile_id && $profile->status === 'approved') {
            return;
        }

        $membership = $user->farms()->where('farms.id', $appointment->farm_id)->first();
        abort_unless($membership !== null, 403, 'You do not have access to this veterinary appointment.');

        if ((int) $appointment->farm()->value('created_by') === (int) $user->id) {
            return;
        }

        $permissions = $membership->pivot->permissions;
        if (is_string($permissions)) {
            $permissions = json_decode($permissions, true);
        }
        $permissions ??= match ($user->role) {
            'farmManager' => ['manageHerd', 'manageFeed', 'viewHealth', 'manageHealth', 'viewReports'],
            'veterinarian' => ['viewHerd', 'manageHealth'],
            'farmWorker' => ['viewHerd', 'viewHealth'],
            default => [],
        };

        $allowed = $write
            ? in_array('manageHealth', $permissions, true)
            : in_array('manageHealth', $permissions, true) || in_array('viewHealth', $permissions, true);
        abort_unless($allowed, 403, 'You do not have permission to access these medical attachments.');
    }

    private function assertAttachmentBelongsToAppointment(VeterinaryAppointment $appointment, VeterinaryAppointmentAttachment $attachment): void
    {
        abort_unless(
            (int) $attachment->veterinary_appointment_id === (int) $appointment->id
                && (int) $attachment->farm_id === (int) $appointment->farm_id,
            404,
        );
    }

    private function audit(
        VeterinaryAppointment $appointment,
        ?VeterinaryAppointmentAttachment $attachment,
        Request $request,
        string $action,
        array $metadata = [],
    ): void {
        VeterinaryAttachmentAudit::create([
            'farm_id' => $appointment->farm_id,
            'veterinary_appointment_id' => $appointment->id,
            'attachment_id' => $attachment?->id,
            'actor_user_id' => $request->user()?->id,
            'action' => $action,
            'metadata' => $metadata,
        ]);
    }

    private function attachmentData(VeterinaryAppointmentAttachment $attachment): array
    {
        return [
            'id' => (string) $attachment->id,
            'appointment_id' => (string) $attachment->veterinary_appointment_id,
            'health_record_id' => $attachment->health_record_id === null ? null : (string) $attachment->health_record_id,
            'original_name' => $attachment->original_name,
            'mime_type' => $attachment->mime_type,
            'size_bytes' => $attachment->size_bytes,
            'category' => $attachment->category,
            'description' => $attachment->description,
            'uploaded_by' => $attachment->uploader?->name,
            'created_at' => $attachment->created_at?->toIso8601String(),
        ];
    }
}
