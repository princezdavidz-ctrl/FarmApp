<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('mpesa_callback_events', function (Blueprint $table) {
            $table->id();
            $table->string('event_type', 80);
            $table->string('outcome', 60);
            $table->string('payment_type', 80)->nullable();
            $table->unsignedBigInteger('payment_id')->nullable();
            $table->string('checkout_request_id')->nullable();
            $table->integer('provider_result_code')->nullable();
            $table->string('receipt_reference')->nullable();
            $table->string('message', 500);
            $table->timestamps();
            $table->index(['event_type', 'created_at']);
            $table->index(['outcome', 'created_at']);
            $table->index(['payment_type', 'payment_id']);
            $table->index(['checkout_request_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('mpesa_callback_events');
    }
};
