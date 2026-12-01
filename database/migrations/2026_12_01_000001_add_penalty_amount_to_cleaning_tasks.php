<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Late-clean penalty (OD3, decided 2026-12-01). A clean finished after its deadline carries one
 * penalty: the room type's 6-hour rate (else its shortest hourly rate), in centavos, fixed when
 * the clean is finished so a later rate change never alters an old report. Null when the clean
 * was on time, or when the type has no hourly rate. It is a report figure for the housekeeper,
 * not a ledger row: nothing is charged or paid through it.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('cleaning_tasks', function (Blueprint $table): void {
            $table->unsignedInteger('penalty_amount')->nullable()->after('is_late');
        });
    }

    public function down(): void
    {
        Schema::table('cleaning_tasks', function (Blueprint $table): void {
            $table->dropColumn('penalty_amount');
        });
    }
};
