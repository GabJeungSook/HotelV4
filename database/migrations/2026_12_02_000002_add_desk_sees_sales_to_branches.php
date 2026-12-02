<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * "Front desk sees sales" (Gab, 2026-12-02): off by default, so the count stays blind. An admin
 * may turn it on for a branch; the desk's "Shift so far" page then shows the shift's sales by kind.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('branches', function (Blueprint $table): void {
            $table->boolean('desk_sees_sales')->default(false)->after('shift_stale_block_minutes');
        });
    }

    public function down(): void
    {
        Schema::table('branches', function (Blueprint $table): void {
            $table->dropColumn('desk_sees_sales');
        });
    }
};
