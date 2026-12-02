<?php

declare(strict_types=1);

namespace App\Models;

use Database\Factories\ChatReadFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

/**
 * How far a person has read a chat thread: unread = messages from others after last_read_id.
 * A user belongs to one branch, so (user, thread) is enough to find the thread.
 */
class ChatRead extends Model
{
    /** @use HasFactory<ChatReadFactory> */
    use HasFactory;

    public const CREATED_AT = null;

    protected $fillable = ['user_id', 'thread', 'last_read_id', 'updated_at'];

    protected function casts(): array
    {
        return ['last_read_id' => 'integer', 'updated_at' => 'immutable_datetime'];
    }
}
