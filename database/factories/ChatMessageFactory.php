<?php

declare(strict_types=1);

namespace Database\Factories;

use App\Models\Branch;
use App\Models\ChatMessage;
use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;

/** @extends Factory<ChatMessage> */
class ChatMessageFactory extends Factory
{
    public function definition(): array
    {
        return [
            'branch_id' => Branch::factory(),
            'thread' => 'group',
            'sender_id' => User::factory(),
            'body' => 'Room 205 needs fresh towels.',
            'created_at' => '2026-12-02 01:00:00',
        ];
    }
}
