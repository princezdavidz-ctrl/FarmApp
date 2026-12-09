<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('veterinary_appointment_attachments', function (Blueprint $table) {
            $table->id();
            $table->foreignId('farm_id')->constrained()->cascadeOnDelete();
            $table->foreignId('veterinary_appointment_id')->constrained()->cascadeOnDelete();
            $table->foreignId('health_record_id')->nullable()->constrained('health_records')->nullOnDelete();
            $table->foreignId('uploaded_by')->nullable()->constrained('users')->nullOnDelete();
            $table->string('disk', 40)->default('local');
            $table->string('storage_path', 500)->unique();
            $table->string('original_name', 255);
            $table->string('mime_type', 100);
            $table->unsignedBigInteger('size_bytes');
            $table->char('sha256', 64);
            $table->string('category', 40)->default('consultation');
            $table->string('description', 500)->nullable();
            $table->timestamps();
            $table->softDeletes();
            $table->index(['veterinary_appointment_id', 'created_at'], 'vet_attach_appointment_created_idx');
            $table->index(['health_record_id', 'created_at'], 'vet_attach_health_record_created_idx');
        });

        Schema::create('veterinary_attachment_audits', function (Blueprint $table) {
            $table->id();
            $table->foreignId('farm_id')->constrained()->cascadeOnDelete();
            $table->foreignId('veterinary_appointment_id')->constrained()->cascadeOnDelete();
            $table->foreignId('attachment_id')->nullable()->constrained('veterinary_appointment_attachments')->nullOnDelete();
            $table->foreignId('actor_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('action', 30);
            $table->json('metadata')->nullable();
            $table->timestamps();
            $table->index(['veterinary_appointment_id', 'created_at'], 'vet_attach_audit_appointment_idx');
            $table->index(['actor_user_id', 'created_at'], 'vet_attach_audit_actor_idx');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('veterinary_attachment_audits');
        Schema::dropIfExists('veterinary_appointment_attachments');
    }
};
