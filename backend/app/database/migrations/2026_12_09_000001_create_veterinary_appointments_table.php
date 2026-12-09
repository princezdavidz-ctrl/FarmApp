<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('veterinary_appointments', function (Blueprint $table) {
            $table->id();
            $table->foreignId('farm_id')->constrained()->cascadeOnDelete();
            $table->foreignId('requester_user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('veterinarian_profile_id')->constrained('veterinarian_profiles')->cascadeOnDelete();
            $table->string('animal_type', 100);
            $table->string('animal_name', 100)->nullable();
            $table->string('service_type', 120);
            $table->text('reason');
            $table->string('location', 255);
            $table->dateTime('scheduled_at');
            $table->string('status', 24)->default('pending');
            $table->text('consultation_notes')->nullable();
            $table->text('diagnosis')->nullable();
            $table->text('treatment')->nullable();
            $table->dateTime('follow_up_at')->nullable();
            $table->foreignId('reviewed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->dateTime('reviewed_at')->nullable();
            $table->dateTime('completed_at')->nullable();
            $table->timestamps();
            $table->index(['veterinarian_profile_id', 'scheduled_at', 'status'], 'vet_appointments_schedule_idx');
            $table->index(['farm_id', 'scheduled_at'], 'vet_appointments_farm_schedule_idx');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('veterinary_appointments');
    }
};
