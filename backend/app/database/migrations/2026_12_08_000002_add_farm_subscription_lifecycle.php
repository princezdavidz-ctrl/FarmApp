<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('subscription_plans', function (Blueprint $table): void {
            $table->unsignedSmallInteger('duration_days')->default(30);
            $table->unsignedSmallInteger('grace_period_days')->default(7);
        });

        Schema::table('farms', function (Blueprint $table): void {
            $table->timestamp('subscription_started_at')->nullable();
            $table->timestamp('subscription_expires_at')->nullable();
            $table->timestamp('subscription_grace_ends_at')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('farms', function (Blueprint $table): void {
            $table->dropColumn([
                'subscription_started_at',
                'subscription_expires_at',
                'subscription_grace_ends_at',
            ]);
        });

        Schema::table('subscription_plans', function (Blueprint $table): void {
            $table->dropColumn(['duration_days', 'grace_period_days']);
        });
    }
};
