<?php

declare(strict_types=1);

use App\Actions\Stays\CheckInGuest;
use App\Actions\Stays\CheckOutGuest;
use App\Enums\ApprovalAction;
use App\Enums\PaymentKind;
use App\Enums\PaymentMethod;
use App\Enums\StayKind;
use App\Enums\StayState;
use App\Exceptions\ActionRefused;
use App\Models\Approval;
use App\Models\Payment;
use App\Queries\StayScreenQuery;
use App\Support\Money;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Str;
use Tests\Support\Hotel;

/*
| A deposit paid by GCash or card is handed back in cash at check-out (Gab, 2026-12-01: refunds
| stay cash), but only with a supervisor's PIN, and the screen says how much of it was not cash.
| Standard 6 hrs ₱350 + key deposit ₱200, paid by GCash.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00');
    Hotel::openShift();
    $this->stay = app(CheckInGuest::class)->handle(
        Hotel::frontdesk(), Hotel::room('105'), 'Gina Lopez', StayKind::Hourly, 6, PaymentMethod::Gcash,
        (string) Str::uuid(), Money::ofCentavos(55000), referenceNo: 'GC-5512',
    );
    $this->checkOut = fn (array $approval = []) => app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $this->stay->fresh(), ...$approval);
});

it('tells the desk how much of the deposit coming back was not paid in cash', function (): void {
    expect(app(StayScreenQuery::class)->checkout($this->stay->fresh(), true, true)['settle']['noncash_refund'])->toBe(20000);
});

it('refuses to hand a GCash deposit back in cash without a supervisor PIN', function (): void {
    expect(fn () => ($this->checkOut)())->toThrow(ActionRefused::class, 'paid by GCash or card')
        ->and($this->stay->fresh()->state)->toBe(StayState::CheckedIn);
});

it('hands a GCash deposit back in cash with a supervisor PIN, and records the approval', function (): void {
    ($this->checkOut)(['approver' => Hotel::supervisor(), 'approverPin' => Hotel::PIN, 'deviceKey' => Hotel::device()]);

    $refund = Payment::query()->where('stay_id', $this->stay->id)->where('kind', PaymentKind::DepositRefund)->sole();
    expect($this->stay->fresh()->state)->toBe(StayState::CheckedOut)
        ->and($refund->method)->toBe(PaymentMethod::Cash)
        ->and($refund->approval_id)->not->toBeNull()
        ->and(Approval::query()->find($refund->approval_id)?->action)->toBe(ApprovalAction::NonCashRefund);
});

it('needs no PIN for a deposit paid in cash', function (): void {
    $cash = Hotel::checkIn('106', 6);
    app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $cash->fresh());

    expect($cash->fresh()->state)->toBe(StayState::CheckedOut);
});
