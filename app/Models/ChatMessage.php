<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\AppendOnly;
use App\Models\Concerns\BelongsToBranch;
use Database\Factories\ChatMessageFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * One chat message between the roomboys and the front desk (Gab, 2026-12-02). `thread` is
 * `group` or `hk-{housekeeper id}`; a message is a quick reply, typed text, or both, and may be
 * tagged with a room. Never edited or deleted.
 */
class ChatMessage extends Model
{
    use AppendOnly;
    use BelongsToBranch;

    /** @use HasFactory<ChatMessageFactory> */
    use HasFactory;

    public const UPDATED_AT = null;

    protected $fillable = ['branch_id', 'thread', 'sender_id', 'quick', 'body', 'room_id', 'created_at'];

    protected function casts(): array
    {
        return ['created_at' => 'immutable_datetime'];
    }

    /** @return BelongsTo<User, $this> */
    public function sender(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    /** @return BelongsTo<Room, $this> */
    public function room(): BelongsTo
    {
        return $this->belongsTo(Room::class);
    }
}
