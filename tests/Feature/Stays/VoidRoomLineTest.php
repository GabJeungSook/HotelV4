<?php

declare(strict_types=1);

use App\Actions\Stays\AddCharges;
use App\Actions\Stays\CancelStay;
use App\Actions\Stays\CheckOutGuest;
use App\Actions\Stays\ExtendStay;
use App\Actions\Stays\VoidLine;
use App\Enums\LineKind;
use App\Enums\PaymentKind;
use App\Enums\PaymentMethod;
use App\Enums\ReasonKind;
use App\Exceptions\ActionRefused;
use App\Models\FolioLine;
use App\Models\Payment;
use App\Services\ReportService;
use App\Support\Money;
use Database\Seeders\DatabaseSeeder;
use Tests\Support\Hotel;

/*
| Voiding a discounted room line (QA 2026-12-01). The check-in payment is allocated +room to the
| room line and −discount to the discount line, so voiding the room line alone used to refund
| the gross room price — more cash than the guest paid. The room line's void now reverses the
| stay's discount with it: the refund is what was actually paid for the room, and the folio
| stays whole. Standard 6 hrs ₱350, Promo −₱50 (6-hour rates).
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00');
    Hotel::openShift();
});

it('refunds what the guest paid for a discounted room, and reverses the discount with the room line', function (): void {
    $stay = Hotel::checkIn('105', 6, discount: Hotel::discount('Promo'));
    $room = FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::Room)->sole();

    app(VoidLine::class)->handle(Hotel::frontdesk(), $room, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());

    $refund = Payment::query()->where('stay_id', $stay->id)->where('kind', PaymentKind::Refund)->sole();
    $discount = FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::Discount)->whereNull('reversal_of_id')->sole();

    expect($refund->amount?->centavos())->toBe(-30000) // ₱350 − ₱50 paid, not ₱350
        ->and(FolioLine::query()->where('reversal_of_id', $discount->id)->exists())->toBeTrue()
        ->and((int) FolioLine::query()->where('stay_id', $stay->id)->whereIn('kind', [LineKind::Room, LineKind::Discount])->get()->sum(fn (FolioLine $l): int => $l->amount?->centavos() ?? 0))->toBe(0);
});

it('voids a discount line on its own without paying anything out', function (): void {
    $stay = Hotel::checkIn('105', 6, discount: Hotel::discount('Promo'));
    $discount = FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::Discount)->sole();

    app(VoidLine::class)->handle(Hotel::frontdesk(), $discount, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());

    expect(Payment::query()->where('stay_id', $stay->id)->where('kind', PaymentKind::Refund)->exists())->toBeFalse()
        ->and(FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::Room)->whereNull('reversal_of_id')->whereDoesntHave('reversal')->exists())->toBeTrue();
});

it('counts a departure on guest movements net of voided charges', function (): void {
    $stay = Hotel::checkIn('105', 6);
    app(AddCharges::class)->handle(Hotel::frontdesk(), $stay, [Hotel::product('Chips')->id => 1]);
    $line = FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::FoodDrink)->sole();
    app(VoidLine::class)->handle(Hotel::frontdesk(), $line, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());
    app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $stay->refresh());
    $this->travelClock(1); // today's report window runs to now

    $rows = collect(app(ReportService::class)->guestMovements(Hotel::branch()->id, '2026-11-12')['rows']);
    $departure = $rows->firstWhere('kind', 'departure');

    expect($departure['amount'])->toBe((int) FolioLine::query()->where('stay_id', $stay->id)->get()->sum(fn (FolioLine $l): int => $l->amount?->centavos() ?? 0));
});

it('counts a stay cancelled after check-in on the occupancy report of the day it was cancelled only', function (): void {
    $stay = Hotel::checkIn('105', 6);
    app(CancelStay::class)->handle(Hotel::frontdesk(), $stay, Hotel::reason(ReasonKind::CancelStay, 'Wrong room checked in'), Hotel::supervisor(), Hotel::PIN, Hotel::device());
    $this->travelClock(1); // today's report window runs to now
    $reports = app(ReportService::class);

    expect($reports->occupancy(Hotel::branch()->id, '2026-11-12')['cancelled'])->toBe(1)
        ->and($reports->occupancy(Hotel::branch()->id, '2026-11-13')['cancelled'])->toBe(0)
        ->and($reports->occupancy(Hotel::branch()->id, '2026-11-20')['cancelled'])->toBe(0);
});

it('takes the hours back when an extension is voided, and restores the cycle', function (): void {
    $stay = Hotel::checkIn('105', 12);
    $before = $stay->fresh();
    $ext = app(ExtendStay::class)->handle(Hotel::frontdesk(), $stay->fresh(), 3, PaymentMethod::Cash, Money::ofPesos(10000));

    app(VoidLine::class)->handle(Hotel::frontdesk(), $ext, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());
    $after = $stay->fresh();

    expect($after->expected_checkout_at?->toDateTimeString())->toBe($before->expected_checkout_at?->toDateTimeString())
        ->and($after->cycle_hours_used)->toBe($before->cycle_hours_used);
});

it('voids only the latest extension, so the cycle can be restored exactly', function (): void {
    $stay = Hotel::checkIn('105', 12);
    $first = app(ExtendStay::class)->handle(Hotel::frontdesk(), $stay->fresh(), 3, PaymentMethod::Cash, Money::ofPesos(10000));
    app(ExtendStay::class)->handle(Hotel::frontdesk(), $stay->fresh(), 3, PaymentMethod::Cash, Money::ofPesos(10000));

    expect(fn () => app(VoidLine::class)->handle(Hotel::frontdesk(), $first, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device()))
        ->toThrow(ActionRefused::class, 'later extension first');
});
