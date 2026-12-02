<?php

declare(strict_types=1);

use App\Actions\Stays\AddCharges;
use App\Actions\Stays\CancelStay;
use App\Actions\Stays\CheckOutGuest;
use App\Actions\Stays\ExtendStay;
use App\Actions\Stays\TransferRoom;
use App\Enums\PaymentMethod;
use App\Enums\ReasonKind;
use App\Support\Money;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Str;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| "Shift so far" (Gab, 2026-12-02): what a supervisor may ask the desk mid-shift — the counts and
| what each guest availed — with no cash figure, unless the admin turned on "Front desk sees sales".
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM Manila
    Hotel::openShift();
    $desk = Hotel::frontdesk();
    $sup = Hotel::supervisor();

    // Four guests: one extended twice and checked out, one moved and kept, one charged a Coke, one cancelled.
    $a = Hotel::checkIn('101', 6, guest: 'Ramon Villaflor');
    app(ExtendStay::class)->handle($desk, $a, 6);
    app(ExtendStay::class)->handle($desk, $a->fresh(), 6);
    $b = Hotel::checkIn('102', 12, guest: 'Liza Mae Tan');
    app(TransferRoom::class)->handle($desk, $b, Hotel::room('103'), Hotel::transferReason('Noise from next room'), $sup, Hotel::PIN, Hotel::device());
    $c = Hotel::checkIn('104', 6, guest: 'Joel Cabahug');
    app(AddCharges::class)->handle($desk, $c, [Hotel::product('Coke in can')->id => 2], (string) Str::uuid());
    $d = Hotel::checkIn('105', 6, guest: 'Grace Dumalagan');
    app(CancelStay::class)->handle($desk, $d, Hotel::reason(ReasonKind::CancelStay, 'Guest changed mind'), $sup, Hotel::PIN, Hotel::device());
    app(CheckOutGuest::class)->handle($desk, $a->fresh(), payWith: PaymentMethod::Cash, amountGiven: Money::ofCentavos(50000));
});

it('gives the desk the counts and what each guest availed, with no peso figure by default', function (): void {
    $response = $this->actingAs(Hotel::frontdesk())->get('/shift/so-far')->assertOk();

    $response->assertInertia(fn (Assert $page) => $page
        ->component('Shift/SoFar')
        ->where('counts', ['in_house' => 2, 'checked_in' => 4, 'checked_out' => 1, 'extended' => 1, 'extensions' => 2, 'transferred' => 1, 'cancelled' => 1])
        ->where('shows_sales', false)
        ->missing('sales')
        ->has('guests', 4)
        ->where('guests.0.guest', 'Grace Dumalagan')
        ->where('guests.0.state', 'cancelled')
        ->where('guests.0.availed', [])
        ->where('guests.3.guest', 'Ramon Villaflor')
        ->where('guests.3.availed.1', ['item' => 'Extension 6 hrs', 'kind' => 'extension', 'count' => 2, 'amount' => null])
        ->where('guests.3.charged', null));

    // The blind count: nothing on the page says what the drawer should hold.
    expect($response->getContent())->not->toContain('expected')->not->toContain('collected');
});

it('adds the sales by kind and per guest once the admin turns it on', function (): void {
    Hotel::branch()->update(['desk_sees_sales' => true]);

    $this->actingAs(Hotel::frontdesk())->get('/shift/so-far')->assertInertia(fn (Assert $page) => $page
        ->where('shows_sales', true)
        ->where('sales.room', 35000 + 50000 + 35000)            // the cancelled stay nets to nothing
        ->where('sales.extension', 50000)
        ->where('sales.food_drink', Hotel::product('Coke in can')->price_amount->centavos() * 2)
        ->where('guests.3.charged', 35000 + 50000)
        ->where('guests.3.availed.1.amount', 50000));
});

it('lets an admin turn "Front desk sees sales" on and off', function (): void {
    $this->actingAs(Hotel::user('ramil.ortega'))->from('/admin/settings')
        ->put('/admin/settings', ['group' => 'shifts', 'desk_sees_sales' => true])->assertRedirect('/admin/settings');
    expect(Hotel::branch()->desk_sees_sales)->toBeTrue();

    $this->put('/admin/settings', ['group' => 'shifts', 'desk_sees_sales' => false]);
    expect(Hotel::branch()->desk_sees_sales)->toBeFalse();
});
