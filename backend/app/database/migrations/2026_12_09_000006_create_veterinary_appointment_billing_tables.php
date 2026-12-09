<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('veterinary_appointment_payments', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('veterinary_appointment_id')->constrained()->restrictOnDelete();
            $table->foreignId('farm_id')->constrained()->restrictOnDelete();
            $table->foreignId('veterinarian_profile_id')->constrained('veterinarian_profiles')->restrictOnDelete();
            $table->foreignId('payer_user_id')->constrained('users')->restrictOnDelete();
            $table->string('service_name_snapshot', 150);
            $table->string('clinic_name_snapshot', 255);
            $table->string('farm_name_snapshot', 255);
            $table->string('provider_name_snapshot', 255);
            $table->decimal('amount', 12, 2);
            $table->char('currency', 3)->default('KES');
            $table->string('phone', 20);
            $table->string('status', 24)->default('pending');
            $table->string('merchant_request_id')->nullable()->index();
            $table->string('checkout_request_id')->nullable()->unique();
            $table->string('mpesa_receipt', 40)->nullable()->unique();
            $table->text('result_description')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->string('invoice_number', 40)->nullable()->unique();
            $table->string('refund_status', 24)->default('none');
            $table->text('refund_reason')->nullable();
            $table->timestamp('refund_requested_at')->nullable();
            $table->text('refund_review_note')->nullable();
            $table->foreignId('refund_reviewed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('refund_reviewed_at')->nullable();
            $table->decimal('refund_amount', 12, 2)->nullable();
            $table->string('refund_external_reference', 120)->nullable();
            $table->text('refund_notes')->nullable();
            $table->foreignId('refunded_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('refunded_at')->nullable();
            $table->timestamps();
            $table->index(['veterinary_appointment_id', 'status']);
            $table->index(['farm_id', 'created_at']);
            $table->index(['veterinarian_profile_id', 'created_at']);
            $table->index(['refund_status', 'created_at']);
        });

        Schema::create('veterinary_appointment_payment_events', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('veterinary_appointment_payment_id')->constrained('veterinary_appointment_payments')->cascadeOnDelete();
            $table->foreignId('actor_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('event', 40);
            $table->json('metadata')->nullable();
            $table->timestamps();
            $table->index(['veterinary_appointment_payment_id', 'created_at'], 'vet_appt_payment_events_idx');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('veterinary_appointment_payment_events');
        Schema::dropIfExists('veterinary_appointment_payments');
    }
};
