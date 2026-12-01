<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * An extension line remembers what it did to the stay (Gab, 2026-12-01): its hours and the
 * stay's cycle_hours_used before it, so voiding it can take the hours off the expected check-out
 * and restore the cycle. Written once with the line (folio_lines stay append-only); null on every
 * other kind of line.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('folio_lines', function (Blueprint $table): void {
            $table->unsignedSmallInteger('extension_hours')->nullable()->after('quantity');
            $table->unsignedSmallInteger('cycle_hours_before')->nullable()->after('extension_hours');
        });
    }

    public function down(): void
    {
        Schema::table('folio_lines', function (Blueprint $table): void {
            $table->dropColumn(['extension_hours', 'cycle_hours_before']);
        });
    }
};
