<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('farms', function (Blueprint $table): void {
            $table->string('verification_status', 24)->default('pending')->index();
            $table->text('verification_note')->nullable();
            $table->timestamp('verification_reviewed_at')->nullable();
            $table->foreignId('verification_reviewed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->string('account_status', 24)->default('active')->index();
            $table->string('account_status_reason', 1000)->nullable();
            $table->timestamp('account_status_changed_at')->nullable();
            $table->foreignId('account_status_changed_by')->nullable()->constrained('users')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('farms', function (Blueprint $table): void {
            $table->dropForeign(['verification_reviewed_by']);
            $table->dropForeign(['account_status_changed_by']);
            $table->dropColumn([
                'verification_status',
                'verification_note',
                'verification_reviewed_at',
                'verification_reviewed_by',
                'account_status',
                'account_status_reason',
                'account_status_changed_at',
                'account_status_changed_by',
            ]);
        });
    }
};
