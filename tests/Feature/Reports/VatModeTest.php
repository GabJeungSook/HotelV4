<?php

declare(strict_types=1);

use App\Actions\Stays\ExtendStay;
use App\Actions\Stays\VoidLine;
use App\Enums\LineKind;
use App\Enums\PaymentMethod;
use App\Enums\ReasonKind;
use App\Models\FolioLine;
use App\Services\CurrentShift;
use App\Services\Reports\Totals;
use App\Services\ReportService;
use App\Support\Money;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Collection;
use Tests\Support\Hotel;

/*
| VAT on the shift totals (ReportService), in both modes. Prices are VAT-inclusive, so vatable +
| vat + exempt always equals net sales — the identity the Z-report checks (ZPaper 'VAT block').
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 03:00:00');
    Hotel::openShift();
    $this->totals = function (): array {
        $shift = app(CurrentShift::class)->find(Hotel::branch()->id);

        return app(ReportService::class)->computeShiftTotals($shift, new Collection, new Collection);
    };
});

it('splits VAT per line in percentage mode', function (): void {
    Hotel::branch()->update(['vat_enabled' => true, 'vat_mode' => 'percent', 'vat_rate_percent' => 12, 'tin' => '123', 'registered_name' => 'Co.']);
    Hotel::checkIn('101', 6);

    $t = ($this->totals)();
    $vat = $t['vat'];

    expect($vat['mode'])->toBe('percent')
        ->and($vat['rate'])->toBe(12)
        ->and($vat['vat'])->toBeGreaterThan(0)
        ->and($vat['vatable'] + $vat['vat'] + $vat['exempt'])->toBe(Totals::int($t, 'sales.total'));
});

it('charges a fixed VAT per taxable transaction in amount mode', function (): void {
    Hotel::branch()->update(['vat_enabled' => true, 'vat_mode' => 'amount', 'vat_amount' => 5000, 'tin' => '123', 'registered_name' => 'Co.']);
    Hotel::checkIn('101', 6);
    Hotel::checkIn('102', 6);

    $t = ($this->totals)();
    $vat = $t['vat'];

    // Two stays → two transactions × ₱50; the split identity still holds.
    expect($vat['mode'])->toBe('amount')
        ->and($vat['amount'])->toBe(5000)
        ->and($vat['vat'])->toBe(10000)
        ->and($vat['vatable'] + $vat['vat'] + $vat['exempt'])->toBe(Totals::int($t, 'sales.total'));
});

/*
| Fixed VAT (Gab, 2026-12-01): one per stay or walk-in sale, counted in the shift where it
| started; a transaction whose lines in that shift net to nothing (fully voided) is not counted.
*/

it('counts a stay\'s fixed VAT only in the shift where it started, not again on a later extension', function (): void {
    Hotel::branch()->update(['vat_enabled' => true, 'vat_mode' => 'amount', 'vat_amount' => 5000, 'tin' => '123', 'registered_name' => 'Co.']);
    $stay = Hotel::checkIn('101', 6);
    $first = app(CurrentShift::class)->find(Hotel::branch()->id);
    $service = app(ReportService::class);

    // The next shift extends the same stay: its sales count there, but no second ₱50.
    $second = Hotel::closeAndHandOver(Hotel::user('mark.sumagaysay'));
    $second = app(CurrentShift::class)->find(Hotel::branch()->id);
    app(ExtendStay::class)->handle(Hotel::user('mark.sumagaysay'), $stay->fresh(), 3, PaymentMethod::Cash, Money::ofPesos(1000));

    expect($second->id)->not->toBe($first->id);
    expect($service->computeShiftTotals($first, new Collection, new Collection)['vat']['vat'])->toBe(5000)
        ->and($service->computeShiftTotals($second, new Collection, new Collection)['vat']['vat'])->toBe(0);
});

it('does not count fixed VAT on a sale voided in full in the same shift', function (): void {
    Hotel::branch()->update(['vat_enabled' => true, 'vat_mode' => 'amount', 'vat_amount' => 5000, 'tin' => '123', 'registered_name' => 'Co.']);
    Hotel::checkIn('101', 6);
    $voided = Hotel::checkIn('102', 6);
    $room = FolioLine::query()->where('stay_id', $voided->id)->where('kind', LineKind::Room)->sole();
    app(VoidLine::class)->handle(Hotel::frontdesk(), $room, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());

    $t = ($this->totals)();
    expect($t['vat']['vat'])->toBe(5000) // one live stay only
        ->and($t['vat']['vatable'] + $t['vat']['vat'] + $t['vat']['exempt'])->toBe(Totals::int($t, 'sales.total'));
});
