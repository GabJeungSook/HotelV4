<?php

declare(strict_types=1);

namespace App\Queries;

use App\Enums\StayState;
use App\Models\Stay;
use App\Support\Clock;

/**
 * The in-house stays of a branch with their due-out time, for the desk alerts: every front desk
 * page polls it and the browser chimes and shows a toast 15 minutes before a room is due out and
 * again the moment it is overdue. Live state only, bounded to the rooms in use; no money.
 */
final class DueOutQuery
{
    public function __construct(private readonly Clock $clock) {}

    /**
     * @return array{now: string, warn_minutes: int, stays: list<array{id: int, room: string, guest: string, due_out_at: string}>}
     */
    public function forBranch(int $branchId): array
    {
        $stays = Stay::query()->withoutGlobalScopes()
            ->with(['room' => fn ($q) => $q->withoutGlobalScopes()])
            ->where('branch_id', $branchId)
            ->where('state', StayState::CheckedIn)
            ->whereNotNull('expected_checkout_at')
            ->orderBy('expected_checkout_at')
            ->get(['id', 'room_id', 'guest_name', 'expected_checkout_at']);

        return [
            'now' => $this->clock->now()->toIso8601String(),
            'warn_minutes' => (int) config('hotel.alerts.due_soon_warn_minutes', 15),
            'stays' => $stays->map(fn (Stay $s): array => [
                'id' => $s->id,
                'room' => (string) ($s->room->number ?? ''),
                'guest' => $s->guest_name,
                'due_out_at' => (string) $s->expected_checkout_at?->toIso8601String(),
            ])->values()->all(),
        ];
    }
}
