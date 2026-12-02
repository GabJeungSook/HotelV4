<?php

declare(strict_types=1);

namespace Database\Factories;

use App\Models\ChatRead;
use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;

/** @extends Factory<ChatRead> */
class ChatReadFactory extends Factory
{
    public function definition(): array
    {
        return [
            'user_id' => User::factory(),
            'thread' => 'group',
            'last_read_id' => 0,
            'updated_at' => '2026-12-02 01:00:00',
        ];
    }
}
