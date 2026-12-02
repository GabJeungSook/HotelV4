<?php

declare(strict_types=1);

namespace App\Actions\Housekeeping;

use App\Enums\CleaningStatus;
use App\Enums\RoomStatus;
use App\Enums\RoomStatusReason;
use App\Exceptions\ActionRefused;
use App\Models\AuditLog;
use App\Models\CleaningTask;
use App\Models\Room;
use App\Models\User;
use App\Services\RoomStatusService;
use App\Support\Clock;
use App\Support\Transaction;

/**
 * "Undo start" on the cleaning screen (33), for a Start tapped by mistake (Gab, 2026-12-02).
 * Only the person cleaning, only within `hotel.housekeeping.undo_start_seconds` of the start.
 * The task goes back to queued as it was: same queued_at (its place in line) and same due_at, so
 * an undo never buys time against the late-clean penalty. The room goes cleaning → uncleaned
 * and an audit row records the undo. Later than that, the room is finished or an admin resets it.
 */
final class UndoStartCleaning
{
    public function __construct(
        private readonly Clock $clock,
        private readonly RoomStatusService $rooms,
        private readonly Transaction $transaction,
    ) {}

    public function handle(User $by, CleaningTask $task): CleaningTask
    {
        return $this->transaction->run(function () use ($by, $task): CleaningTask {
            $room = Room::query()->withoutGlobalScopes()->lockForUpdate()->findOrFail($task->room_id);
            $locked = CleaningTask::query()->withoutGlobalScopes()->lockForUpdate()->findOrFail($task->id);

            if ($locked->status !== CleaningStatus::InProgress || $locked->cleaned_by !== $by->id || $locked->started_at === null) {
                throw ActionRefused::because("You are not cleaning Room {$room->number}. Nothing was changed.");
            }

            $now = $this->clock->now();

            if ($now->greaterThan($locked->started_at->addSeconds(self::window()))) {
                throw ActionRefused::because("Undo is only for the first 2 minutes. Finish Room {$room->number}, or ask an admin to reset it.");
            }

            $before = ['status' => CleaningStatus::InProgress->value, 'cleaned_by' => $locked->cleaned_by, 'started_at' => $locked->started_at->toIso8601String()];

            $locked->update(['status' => CleaningStatus::Queued, 'started_at' => null, 'cleaned_by' => null]);

            $this->rooms->transition($room, RoomStatus::Uncleaned, RoomStatusReason::CleanUndo, by: $by);

            AuditLog::query()->create([
                'branch_id' => $locked->branch_id,
                'actor_id' => $by->id,
                'action' => 'cleaning.undo_start',
                'subject_type' => 'cleaning_task',
                'subject_id' => $locked->id,
                'before_json' => $before,
                'after_json' => ['status' => CleaningStatus::Queued->value, 'room' => $room->number],
                'created_at' => $now,
            ]);

            return $locked;
        });
    }

    /** Seconds after the start in which the cleaner may undo it. */
    public static function window(): int
    {
        return (int) config('hotel.housekeeping.undo_start_seconds', 120);
    }
}
