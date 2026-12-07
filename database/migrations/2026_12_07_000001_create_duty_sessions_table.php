<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Roomboy on/off duty (Gab, 2026-12-07). A housekeeper taps "On duty" when they arrive and
 * "Off duty" when they leave; the desk can set them off duty, and a session older than
 * hotel.housekeeping.max_duty_hours ends by itself. Only on-duty roomboys count for "Next in line",
 * can start a room and get phone alerts. One open session per roomboy: `open_user_id` is the user
 * while the session is open and NULL once it ends, under a unique key.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('duty_sessions', function (Blueprint $table): void {
            $table->id();
            $table->unsignedBigInteger('branch_id');
            $table->unsignedBigInteger('user_id');
            $table->timestamp('started_at');
            $table->timestamp('ended_at')->nullable();
            $table->unsignedBigInteger('ended_by')->nullable();        // the desk user, for 'desk'
            $table->enum('end_reason', ['roomboy', 'desk', 'auto'])->nullable();
            $table->unsignedBigInteger('open_user_id')->nullable()
                ->storedAs('IF(ended_at IS NULL, user_id, NULL)');

            $table->unique('open_user_id', 'duty_sessions_one_open_per_user');
            $table->index(['user_id', 'started_at'], 'duty_sessions_user_idx');
            $table->index(['branch_id', 'ended_at'], 'duty_sessions_branch_idx');
            $table->foreign('branch_id', 'duty_sessions_branch_fk')->references('id')->on('branches');
            $table->foreign('user_id', 'duty_sessions_user_fk')->references('id')->on('users');
            $table->foreign('ended_by', 'duty_sessions_ended_by_fk')->references('id')->on('users');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('duty_sessions');
    }
};
