<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('users', 'email_verified_at')) {
            Schema::table('users', function ($table): void {
                $table->timestamp('email_verified_at')->nullable();
            });
        }

        // Existing accounts predate mandatory registration OTP and remain trusted.
        DB::table('users')
            ->whereNull('email_verified_at')
            ->update(['email_verified_at' => DB::raw('created_at')]);
    }

    public function down(): void
    {
        // Keep the framework-standard email_verified_at column intact.
    }
};
