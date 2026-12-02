<?php

declare(strict_types=1);

namespace App\Actions\Chat;

use App\Enums\Role;
use App\Exceptions\ActionRefused;
use App\Models\ChatMessage;
use App\Models\ChatRead;
use App\Models\Room;
use App\Models\User;
use App\Queries\ChatQuery;
use App\Support\Clock;
use App\Support\Transaction;

/**
 * Send a chat message (Gab, 2026-12-02): a quick reply, typed text, or both, optionally about a
 * room. Refused in a thread the sender may not use, with a quick reply not meant for their role,
 * or with a room of another branch. The sender has read their own thread up to it.
 */
final class SendChatMessage
{
    public function __construct(
        private readonly ChatQuery $chat,
        private readonly Clock $clock,
        private readonly Transaction $transaction,
    ) {}

    public function handle(User $by, string $thread, ?string $quick, ?string $body, ?int $roomId = null): ChatMessage
    {
        $body = $body === null ? null : (trim($body) === '' ? null : mb_substr(trim($body), 0, 500));

        if (! $this->chat->canUse($by, $thread)) {
            throw ActionRefused::because('You cannot write in this conversation.');
        }

        $allowed = (array) config($by->role === Role::Housekeeper ? 'hotel.chat.quick' : 'hotel.chat.desk_quick', []);

        if ($quick !== null && ! array_key_exists($quick, $allowed)) {
            throw ActionRefused::because('That quick message is not available.');
        }

        if ($quick === null && $body === null) {
            throw ActionRefused::because('Type a message first.');
        }

        if ($roomId !== null && ! Room::query()->whereKey($roomId)->exists()) {
            throw ActionRefused::because('That room is not in this branch.');
        }

        return $this->transaction->run(function () use ($by, $thread, $quick, $body, $roomId): ChatMessage {
            $now = $this->clock->now();
            $message = ChatMessage::query()->create([
                'branch_id' => $by->branch_id,
                'thread' => $thread,
                'sender_id' => $by->id,
                'quick' => $quick,
                'body' => $body,
                'room_id' => $roomId,
                'created_at' => $now,
            ]);

            ChatRead::query()->updateOrCreate(['user_id' => $by->id, 'thread' => $thread], ['last_read_id' => $message->id, 'updated_at' => $now]);

            return $message;
        });
    }
}
