<?php

declare(strict_types=1);

namespace App\Queries;

use App\Models\DutySession;
use App\Models\User;
use App\Support\Clock;

/**
 * Roomboy duty and presence (Gab, 2026-12-07). "On duty" is the roomboy's own switch (an open
 * duty_sessions row); "online" is their phone having reached the server in the last
 * hotel.housekeeping.online_minutes. Together they give the status the desk sees in the chat:
 * online (on duty and connected), unreachable (on duty, no contact lately) or off duty.
 *
 * @phpstan-type Presence array{state: 'online'|'unreachable'|'off', on_duty_since: string|null, last_seen_at: string|null}
 */
final class DutyQuery
{
    public function __construct(private readonly Clock $clock) {}

    public function open(User $user): ?DutySession
    {
        return DutySession::query()->withoutGlobalScopes()->where('user_id', $user->id)->whereNull('ended_at')->first();
    }

    public function isOnDuty(User $user): bool
    {
        return DutySession::query()->withoutGlobalScopes()->where('user_id', $user->id)->whereNull('ended_at')->exists();
    }

    /**
     * The presence of each of these housekeepers, keyed by user id.
     *
     * @param  iterable<User>  $users
     * @return array<int, Presence>
     */
    public function presence(iterable $users): array
    {
        $list = is_array($users) ? $users : iterator_to_array($users, false);
        $ids = array_map(static fn (User $u): int => $u->id, $list);
        $open = DutySession::query()->withoutGlobalScopes()->whereIn('user_id', $ids)->whereNull('ended_at')->pluck('started_at', 'user_id');
        $since = $this->clock->now()->subMinutes((int) config('hotel.housekeeping.online_minutes', 2));

        $out = [];
        foreach ($list as $u) {
            $start = $open[$u->id] ?? null;
            $seen = $u->last_seen_at;
            $out[$u->id] = [
                'state' => $start === null ? 'off' : ($seen !== null && $seen->greaterThanOrEqualTo($since) ? 'online' : 'unreachable'),
                'on_duty_since' => $start?->toIso8601String(),
                'last_seen_at' => $seen?->toIso8601String(),
            ];
        }

        return $out;
    }
}
