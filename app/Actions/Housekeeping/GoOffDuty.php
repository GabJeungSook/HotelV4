<?php

declare(strict_types=1);

namespace App\Actions\Housekeeping;

use App\Enums\CleaningStatus;
use App\Enums\DutyEndReason;
use App\Enums\Role;
use App\Exceptions\ActionRefused;
use App\Models\CleaningTask;
use App\Models\DutySession;
use App\Models\User;
use App\Support\Clock;
use App\Support\Transaction;

/**
 * Ends a roomboy's duty session (Gab, 2026-12-07): by the roomboy ("Off duty"), by the front desk
 * or a supervisor of the same branch ("Set off duty" in the chat, for someone who forgot), or by
 * the EndLongDuty job after max_duty_hours. A roomboy cannot go off duty in the middle of a room;
 * the desk and the job can (the room stays in progress for the desk to reset). Already off duty
 * is not an error. Returns the ended session, or null when there was none.
 */
final class GoOffDuty
{
    public function __construct(
        private readonly Clock $clock,
        private readonly Transaction $transaction,
    ) {}

    public function handle(?User $by, User $roomboy, DutyEndReason $reason): ?DutySession
    {
        $this->authorize($by, $roomboy, $reason);

        return $this->transaction->run(function () use ($by, $roomboy, $reason): ?DutySession {
            User::query()->withoutGlobalScopes()->whereKey($roomboy->id)->lockForUpdate()->first();
            $open = DutySession::query()->withoutGlobalScopes()->where('user_id', $roomboy->id)->whereNull('ended_at')->first();

            if ($open === null) {
                return null;
            }

            if ($reason === DutyEndReason::Roomboy && CleaningTask::query()->withoutGlobalScopes()
                ->where('cleaned_by', $roomboy->id)->where('status', CleaningStatus::InProgress)->exists()) {
                throw ActionRefused::because('Finish the room you are cleaning first.');
            }

            $open->update([
                'ended_at' => $this->clock->now(),
                'ended_by' => $reason === DutyEndReason::Desk ? $by?->id : null,
                'end_reason' => $reason,
            ]);

            return $open;
        });
    }

    private function authorize(?User $by, User $roomboy, DutyEndReason $reason): void
    {
        if ($roomboy->role !== Role::Housekeeper) {
            throw ActionRefused::because('Only housekeepers go on and off duty.');
        }

        $allowed = match ($reason) {
            DutyEndReason::Roomboy => $by?->id === $roomboy->id,
            DutyEndReason::Desk => $by !== null && in_array($by->role, [Role::Frontdesk, Role::Supervisor], true) && $by->branch_id === $roomboy->branch_id,
            DutyEndReason::Auto => $by === null,
        };

        if (! $allowed) {
            throw ActionRefused::because('You cannot set this housekeeper off duty.');
        }
    }
}
