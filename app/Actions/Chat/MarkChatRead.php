<?php

declare(strict_types=1);

namespace App\Actions\Chat;

use App\Exceptions\ActionRefused;
use App\Models\ChatRead;
use App\Models\User;
use App\Queries\ChatQuery;
use App\Support\Clock;
use App\Support\Transaction;

/**
 * The reader has seen a thread up to a message (the thread is open on their screen). The mark
 * only moves forward and never past the thread's newest message.
 */
final class MarkChatRead
{
    public function __construct(
        private readonly ChatQuery $chat,
        private readonly Clock $clock,
        private readonly Transaction $transaction,
    ) {}

    public function handle(User $by, string $thread, int $upTo): void
    {
        if (! $this->chat->canUse($by, $thread)) {
            throw ActionRefused::because('You cannot read this conversation.');
        }

        $this->transaction->run(function () use ($by, $thread, $upTo): void {
            $read = ChatRead::query()->where('user_id', $by->id)->where('thread', $thread)->lockForUpdate()->first();
            $mark = min(max($upTo, $read->last_read_id ?? 0), $this->chat->lastId($thread));

            if ($read === null) {
                ChatRead::query()->create(['user_id' => $by->id, 'thread' => $thread, 'last_read_id' => $mark, 'updated_at' => $this->clock->now()]);
            } elseif ($mark > $read->last_read_id) {
                $read->update(['last_read_id' => $mark, 'updated_at' => $this->clock->now()]);
            }
        });
    }
}
