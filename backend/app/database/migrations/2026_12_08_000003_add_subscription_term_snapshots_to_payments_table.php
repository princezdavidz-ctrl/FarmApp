<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('payments', function (Blueprint $table) {
            // Nullable for historical payment records; new payment requests snapshot both values.
            $table->unsignedInteger('duration_days')->nullable()->after('currency');
            $table->unsignedInteger('grace_period_days')->nullable()->after('duration_days');
        });
    }

    public function down(): void
    {
        Schema::table('payments', function (Blueprint $table) {
            $table->dropColumn(['duration_days', 'grace_period_days']);
        });
    }
};
