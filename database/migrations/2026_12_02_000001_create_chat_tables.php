<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Roomboy ↔ front desk chat (Gab, 2026-12-02). Two kinds of thread per branch: `group` (every
 * housekeeper and the front desk) and `hk-{user id}` (one housekeeper and the front desk).
 * Messages are never edited or deleted. chat_reads keeps how far each person has read a thread.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('chat_messages', function (Blueprint $table): void {
            $table->id();
            $table->unsignedBigInteger('branch_id');
            $table->string('thread', 24);                         // 'group' or 'hk-{housekeeper id}'
            $table->unsignedBigInteger('sender_id');
            $table->string('quick', 40)->nullable();              // a quick reply key (config hotel.chat)
            $table->string('body', 500)->nullable();              // typed text; a quick reply may have none
            $table->unsignedBigInteger('room_id')->nullable();    // the room it is about, when tagged
            $table->timestamp('created_at');

            $table->index(['branch_id', 'thread', 'id'], 'chat_messages_thread_idx');
            $table->foreign('branch_id', 'chat_messages_branch_fk')->references('id')->on('branches');
            $table->foreign('sender_id', 'chat_messages_sender_fk')->references('id')->on('users');
            $table->foreign('room_id', 'chat_messages_room_fk')->references('id')->on('rooms');
        });

        Schema::create('chat_reads', function (Blueprint $table): void {
            $table->id();
            $table->unsignedBigInteger('user_id');
            $table->string('thread', 24);
            $table->unsignedBigInteger('last_read_id');          // chat_messages.id read up to
            $table->timestamp('updated_at')->nullable();

            $table->unique(['user_id', 'thread'], 'chat_reads_user_thread_unique');
            $table->foreign('user_id', 'chat_reads_user_fk')->references('id')->on('users');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('chat_reads');
        Schema::dropIfExists('chat_messages');
    }
};
