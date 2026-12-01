<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\Role;
use App\Enums\ShiftStatus;
use App\Models\CashMovement;
use App\Models\FolioLine;
use App\Models\Payment;
use App\Models\ShiftSession;
use App\Models\User;

/**
 * The blind count reaches past the front desk (golden rule 9, TRD §4.10): a supervisor who
 * recorded money on a shift that is not closed yet must not see that shift's takings anywhere,
 * or the count they make at close is no longer blind. Reports (37, 37b), the dashboard (49) and
 * Stats apply it the same way (Gab, 2026-12-01).
 */
final class BlindRule
{
    public static function recordedMoney(ShiftSession $shift, User $user): bool
    {
        foreach ([FolioLine::class, Payment::class, CashMovement::class] as $model) {
            if ($model::query()->withoutGlobalScopes()->where('shift_session_id', $shift->id)->where('created_by', $user->id)->exists()) {
                return true;
            }
        }

        return false;
    }

    /** True when this reader may not see the branch's live (open-shift) money figures. */
    public function hidesLiveMoney(User $user, int $branchId): bool
    {
        if ($user->role !== Role::Supervisor) {
            return false;
        }

        return ShiftSession::query()->withoutGlobalScopes()
            ->where('branch_id', $branchId)->where('status', '!=', ShiftStatus::Closed)->get()
            ->contains(fn (ShiftSession $s): bool => self::recordedMoney($s, $user));
    }
}
