<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('health_records', function (Blueprint $table) {
            $table->foreignId('veterinary_appointment_id')
                ->nullable()
                ->unique()
                ->constrained('veterinary_appointments')
                ->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('health_records', function (Blueprint $table) {
            $table->dropConstrainedForeignId('veterinary_appointment_id');
        });
    }
};
