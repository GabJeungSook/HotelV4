<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Print slips automatically (Gab, 2026-12-01): on, the check-in slip opens the print dialog by
 * itself (as before); off, the slip page shows a Print button instead, for a desk with no printer
 * or one that prints only on request.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('branches', function (Blueprint $table): void {
            $table->boolean('auto_print_slips')->default(true)->after('house_rules');
        });
    }

    public function down(): void
    {
        Schema::table('branches', function (Blueprint $table): void {
            $table->dropColumn('auto_print_slips');
        });
    }
};
