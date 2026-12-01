<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Redo count keeps every count (Gab, 2026-12-01). A redo no longer deletes the mistaken
 * cash_counts row: it writes a cash_count_redos row pointing at it, with the supervisor's
 * approval. The shift's current count is its cash_counts row with no redo (as a voided folio
 * line is one with a reversal). Both tables stay append-only, so a shift can now hold several
 * counts and cash_counts.shift_session_id is no longer unique.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('cash_counts', function (Blueprint $table): void {
            $table->index('shift_session_id', 'cash_counts_shift_idx'); // keeps the foreign key indexed
        });

        Schema::table('cash_counts', function (Blueprint $table): void {
            $table->dropUnique('cash_counts_shift_unique');
        });

        Schema::create('cash_count_redos', function (Blueprint $table): void {
            $table->id();
            $table->unsignedBigInteger('cash_count_id');
            $table->unsignedBigInteger('approval_id');
            $table->unsignedBigInteger('created_by');
            $table->timestamp('created_at');

            $table->unique('cash_count_id', 'cash_count_redos_count_unique');
            $table->foreign('cash_count_id', 'cash_count_redos_count_fk')->references('id')->on('cash_counts');
            $table->foreign('approval_id', 'cash_count_redos_approval_fk')->references('id')->on('approvals');
            $table->foreign('created_by', 'cash_count_redos_user_fk')->references('id')->on('users');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('cash_count_redos');

        Schema::table('cash_counts', function (Blueprint $table): void {
            $table->unique('shift_session_id', 'cash_counts_shift_unique');
        });

        Schema::table('cash_counts', function (Blueprint $table): void {
            $table->dropIndex('cash_counts_shift_idx');
        });
    }
};
