<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('driver_earning_audits', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('driver_earning_id')->constrained('driver_earnings')->cascadeOnDelete();
            $table->foreignId('actor_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('action', 80);
            $table->json('metadata')->nullable();
            $table->timestamps();
            $table->index(['driver_earning_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('driver_earning_audits');
    }
};
