<?php

declare(strict_types=1);

namespace App\Queries;

use App\Enums\CleaningStatus;
use App\Models\CleaningTask;
use App\Models\DutySession;
use App\Models\User;

/**
 * What the roomboy's phone checks in the background while on duty (Gab, 2026-12-07), every
 * hotel.housekeeping.pulse_seconds: whether they are still on duty (and why not, if the desk or the
 * 12-hour limit ended it), the newest room waiting on their floors, the rooms they may start now,
 * and the chat summary. The app compares it with the last pulse and raises phone notifications for
 * what is new. Small on purpose: no lists, no money.
 */
final class PulseQuery
{
    public function __construct(
        private readonly CleaningQuery $cleaning,
        private readonly ChatQuery $chat,
    ) {}

    /** @return array<string, mixed> */
    public function for(User $user): array
    {
        $duty = $this->cleaning->openDuty($user);
        $last = $duty === null
            ? DutySession::query()->withoutGlobalScopes()->where('user_id', $user->id)->whereNotNull('ended_at')->orderByDesc('ended_at')->first()
            : null;

        $newest = $this->cleaning->queuedOnFloors($user)->orderByDesc('cleaning_tasks.id')->with('room')->first();
        $startable = $this->cleaning->startableIds($user);
        $rooms = $startable === [] ? [] : CleaningTask::query()->whereIn('id', $startable)->with('room')->get()
            ->sortBy(fn (CleaningTask $t): int => (int) array_search($t->id, $startable, true))
            ->map(fn (CleaningTask $t): ?string => $t->room?->number)->values()->all();

        return [
            'on_duty' => $duty !== null,
            'on_duty_since' => $duty?->started_at->toIso8601String(),
            'ended' => $last === null ? null : [
                'reason' => $last->end_reason?->value,
                'label' => $last->end_reason?->label(),
                'at' => $last->ended_at?->toIso8601String(),
            ],
            'queue' => [
                'waiting' => $this->cleaning->queuedOnFloors($user)->count(),
                'newest_id' => $newest?->id,
                'newest_room' => $newest?->room?->number,
                'startable_ids' => $startable,
                'startable_rooms' => $rooms,
                'cleaning' => CleaningTask::query()->where('cleaned_by', $user->id)->where('status', CleaningStatus::InProgress)->exists(),
            ],
            'chat' => $this->chat->summary($user),
            'pulse_seconds' => (int) config('hotel.housekeeping.pulse_seconds', 30),
        ];
    }
}
