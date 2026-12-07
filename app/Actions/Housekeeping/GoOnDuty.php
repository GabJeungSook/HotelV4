<?php

declare(strict_types=1);

namespace App\Actions\Housekeeping;

use App\Enums\Role;
use App\Exceptions\ActionRefused;
use App\Models\DutySession;
use App\Models\User;
use App\Support\Clock;
use App\Support\DuplicateKey;
use App\Support\Transaction;
use Illuminate\Database\QueryException;

/**
 * "On duty" on the roomboy's queue (Gab, 2026-12-07). Opens a duty session; already on duty is
 * not an error (a double tap, or two phones) and returns the open session. Locks the roomboy's
 * user row so two taps cannot race; duty_sessions_one_open_per_user backs it up.
 */
final class GoOnDuty
{
    public function __construct(
        private readonly Clock $clock,
        private readonly Transaction $transaction,
    ) {}

    public function handle(User $by): DutySession
    {
        if ($by->role !== Role::Housekeeper || $by->branch_id === null) {
            throw ActionRefused::because('Only housekeepers go on duty.');
        }

        try {
            return $this->transaction->run(function () use ($by): DutySession {
                User::query()->withoutGlobalScopes()->whereKey($by->id)->lockForUpdate()->first();
                $open = DutySession::query()->withoutGlobalScopes()->where('user_id', $by->id)->whereNull('ended_at')->first();

                return $open ?? DutySession::query()->create([
                    'branch_id' => $by->branch_id,
                    'user_id' => $by->id,
                    'started_at' => $this->clock->now(),
                ]);
            });
        } catch (QueryException $e) {
            if (DuplicateKey::on($e, 'duty_sessions_one_open_per_user')) {
                return DutySession::query()->withoutGlobalScopes()->where('user_id', $by->id)->whereNull('ended_at')->firstOrFail();
            }

            throw $e;
        }
    }
}
