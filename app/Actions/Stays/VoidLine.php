<?php

declare(strict_types=1);

namespace App\Actions\Stays;

use App\Actions\Auth\ApproveByPin;
use App\Enums\ApprovalAction;
use App\Enums\LineKind;
use App\Enums\ReasonKind;
use App\Enums\StayState;
use App\Exceptions\ActionRefused;
use App\Models\FolioLine;
use App\Models\Reason;
use App\Models\Stay;
use App\Models\User;
use App\Services\CurrentShift;
use App\Services\StayLedger;
use App\Support\ReasonText;
use App\Support\Transaction;

/**
 * Void one folio line with a reason and a supervisor's approval (dialog 15 → sheet 14,
 * DATABASE_SCHEMA §8.9, APP_FLOW §4.11). Nothing is deleted: a reversing line is posted to
 * the open shift, what had been paid on the line is refunded in cash, and stock comes back.
 */
final class VoidLine
{
    public function __construct(
        private readonly CurrentShift $currentShift,
        private readonly StayLedger $ledger,
        private readonly ApproveByPin $approveByPin,
        private readonly Transaction $transaction,
    ) {}

    public function handle(
        User $by,
        FolioLine $line,
        Reason $reason,
        User $approver,
        string $approverPin,
        string $deviceKey,
        ?string $note = null,
    ): FolioLine {
        $text = ReasonText::for($reason, ReasonKind::VoidLine, $note);

        return $this->transaction->run(function () use ($by, $line, $reason, $approver, $approverPin, $deviceKey, $text): FolioLine {
            $shift = $this->currentShift->forWrite($line->branch_id);

            if ($line->stay_id === null) {
                throw ActionRefused::lineNotVoidable('Walk-in sales are voided from the POS.');
            }

            $stay = Stay::query()->withoutGlobalScopes()->lockForUpdate()->findOrFail($line->stay_id);
            $target = FolioLine::query()->withoutGlobalScopes()->withExists('reversal')->findOrFail($line->id);

            if ($stay->state !== StayState::CheckedIn) {
                throw ActionRefused::stayNotInHouse($stay->code);
            }

            if ($target->reversal_of_id !== null) {
                throw ActionRefused::lineNotVoidable('A void cannot be voided.');
            }

            if ((bool) $target->getAttribute('reversal_exists')) {
                throw ActionRefused::lineNotVoidable('This line is already voided.');
            }

            // An extension changed the stay's time: only the latest one can be voided (so the cycle
            // goes back exactly), and the void takes its hours back (Gab, 2026-12-01).
            if ($target->kind === LineKind::Extension) {
                $later = FolioLine::query()->withoutGlobalScopes()
                    ->where('stay_id', $stay->id)->where('kind', LineKind::Extension)
                    ->whereNull('reversal_of_id')->whereDoesntHave('reversal')
                    ->where('id', '>', $target->id)->exists();

                if ($later) {
                    throw ActionRefused::lineNotVoidable('Void the later extension first.');
                }
            }

            $approval = $this->approveByPin->handle(
                $approver, $approverPin, $deviceKey, $by, $stay->branch_id,
                ApprovalAction::VoidLine, 'folio_line', $target->id, $text,
                "{$stay->code} · {$target->description} · ".($target->amount?->format() ?? ''),
                $reason->id,
            );

            // A room line's price was paid net of the stay's discount (the check-in payment is
            // allocated +room to the room line and −discount to the discount line), so the room
            // line is voided together with the open discount: the refund is what was actually
            // paid, never the gross room price, and the folio stays whole (QA 2026-12-01).
            $lines = [$target];

            if ($target->kind === LineKind::Room) {
                $discounts = FolioLine::query()->withoutGlobalScopes()
                    ->where('stay_id', $stay->id)
                    ->where('kind', LineKind::Discount)
                    ->whereNull('reversal_of_id')
                    ->whereDoesntHave('reversal')
                    ->get()
                    ->all();
                $lines = [...$lines, ...$discounts];
            }

            $this->ledger->reverse($shift, $stay, $by, $lines, $text, $approval->id);

            if ($target->kind === LineKind::Extension && $stay->expected_checkout_at !== null) {
                // Lines from before 2026-12-01 carry no hours: read them from "Extension N hrs".
                $hours = $target->extension_hours ?? (preg_match('/(\d+)\s*hrs?/', (string) $target->description, $m) === 1 ? (int) $m[1] : 0);
                $stay->update([
                    'expected_checkout_at' => $stay->expected_checkout_at->subHours($hours),
                    'cycle_hours_used' => $target->cycle_hours_before ?? max(0, (int) $stay->cycle_hours_used - $hours),
                ]);
            }

            return FolioLine::query()->withoutGlobalScopes()->where('reversal_of_id', $target->id)->sole();
        });
    }
}
