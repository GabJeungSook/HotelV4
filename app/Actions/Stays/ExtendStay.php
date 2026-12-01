<?php

declare(strict_types=1);

namespace App\Actions\Stays;

use App\Enums\LineKind;
use App\Enums\PaymentMethod;
use App\Enums\StayState;
use App\Exceptions\ActionRefused;
use App\Models\Branch;
use App\Models\FolioLine;
use App\Models\Stay;
use App\Models\User;
use App\Services\CurrentShift;
use App\Services\Pricing\RateCard;
use App\Services\PricingService;
use App\Services\StayLedger;
use App\Support\DuplicateKey;
use App\Support\Money;
use App\Support\Transaction;
use Illuminate\Database\QueryException;

/**
 * Extend a stay (screen 12, DATABASE_SCHEMA §8.5, APP_FLOW §4.9). PricingService gives the
 * amount and the new cycle_hours_used (TRD §4.3); an extension line is written and the
 * expected check-out moves by the hours bought. With a payment it continues into
 * TakePayment's step in the same transaction.
 *
 * The form's idempotency key goes on the extension line (migration 000040): a repeated key
 * returns the first line and writes nothing, so a double tap or a retry never extends the stay
 * or charges the guest twice.
 */
final class ExtendStay
{
    public function __construct(
        private readonly CurrentShift $currentShift,
        private readonly PricingService $pricing,
        private readonly StayLedger $ledger,
        private readonly Transaction $transaction,
    ) {}

    public function handle(
        User $by,
        Stay $stay,
        int $hours,
        ?PaymentMethod $payWith = null,
        ?Money $amountGiven = null,
        ?string $referenceNo = null,
        bool $keepChangeAsDeposit = false,
        ?string $idempotencyKey = null,
    ): FolioLine {
        if ($idempotencyKey !== null && ($existing = $this->replay($idempotencyKey)) !== null) {
            return $existing;
        }

        try {
            return $this->transaction->run(function () use ($by, $stay, $hours, $payWith, $amountGiven, $referenceNo, $keepChangeAsDeposit, $idempotencyKey): FolioLine {
                $shift = $this->currentShift->forPayment($stay->branch_id);
                $locked = Stay::query()->withoutGlobalScopes()->lockForUpdate()->findOrFail($stay->id);

                if ($locked->state !== StayState::CheckedIn || $locked->expected_checkout_at === null) {
                    throw ActionRefused::stayNotInHouse($locked->code);
                }

                $quote = $this->pricing->quoteExtension(
                    RateCard::forBranch(Branch::query()->findOrFail($locked->branch_id)),
                    $locked->room_type_id, $locked->stay_kind, $locked->cycle_hours_used, $hours,
                );

                // The line remembers its hours and the cycle before it, so a void can undo it.
                $line = $this->ledger->line(
                    $shift, $locked, $by, LineKind::Extension, "Extension {$hours} hrs", $quote->amount,
                    idempotencyKey: $idempotencyKey, extensionHours: $hours, cycleHoursBefore: $locked->cycle_hours_used,
                );

                $locked->update([
                    'expected_checkout_at' => $locked->expected_checkout_at->addHours($hours),
                    'cycle_hours_used' => $quote->cycleHoursUsed,
                ]);

                if ($payWith !== null) {
                    $this->ledger->collect($shift, $locked, $by, $payWith, $amountGiven ?? $quote->amount, $referenceNo, $keepChangeAsDeposit);
                }

                return $line;
            });
        } catch (QueryException $e) {
            if ($idempotencyKey !== null && DuplicateKey::on($e, 'folio_lines_idempotency_unique')) {
                return $this->replay($idempotencyKey) ?? throw $e;
            }

            throw $e;
        }
    }

    private function replay(string $idempotencyKey): ?FolioLine
    {
        return FolioLine::query()->withoutGlobalScopes()->where('idempotency_key', $idempotencyKey)->first();
    }
}
