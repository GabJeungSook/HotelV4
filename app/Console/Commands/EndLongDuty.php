<?php

declare(strict_types=1);

namespace App\Console\Commands;

use App\Actions\Housekeeping\GoOffDuty;
use App\Enums\DutyEndReason;
use App\Models\DutySession;
use App\Models\User;
use App\Support\Clock;
use Illuminate\Console\Command;

/**
 * Every five minutes (Gab, 2026-12-07): a roomboy who forgot to tap "Off duty" is set off duty
 * once their session is older than hotel.housekeeping.max_duty_hours, so their phone goes quiet
 * and the desk stops counting them for "Next in line". The app tells them when it next checks in.
 */
final class EndLongDuty extends Command
{
    protected $signature = 'homi:end-long-duty';

    protected $description = 'Set roomboys off duty after the longest allowed duty session';

    public function handle(Clock $clock, GoOffDuty $offDuty): int
    {
        $cutoff = $clock->now()->subHours((int) config('hotel.housekeeping.max_duty_hours', 12));
        $ended = 0;

        DutySession::query()->withoutGlobalScopes()->whereNull('ended_at')->where('started_at', '<=', $cutoff)
            ->pluck('user_id')
            ->each(function (int $userId) use ($offDuty, &$ended): void {
                $user = User::query()->withoutGlobalScopes()->find($userId);

                if ($user !== null && $offDuty->handle(null, $user, DutyEndReason::Auto) !== null) {
                    $ended++;
                }
            });

        $this->info("Set {$ended} roomboy(s) off duty.");

        return self::SUCCESS;
    }
}
