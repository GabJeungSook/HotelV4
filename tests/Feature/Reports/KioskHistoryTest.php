<?php

declare(strict_types=1);

use App\Actions\Stays\CheckOutGuest;
use App\Actions\Stays\ConfirmKioskHold;
use App\Actions\Stays\HoldRoom;
use App\Actions\Stays\ReleaseKioskHold;
use App\Enums\PaymentMethod;
use App\Enums\StayKind;
use App\Models\RoomType;
use App\Models\Stay;
use App\Services\HoldExpiry;
use App\Services\ReportService;
use App\Support\Clock;
use App\Support\Money;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Str;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| Kiosk history report (new, admin and supervisor): every kiosk hold over a day/week/month or
| overall with its outcome, and the checkouts asked for at the kiosk. Read-only from stays.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    config(['hotel.kiosk.holds_per_minute' => 100, 'hotel.kiosk.max_open_holds' => 100]);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM in Manila
    Hotel::openShift();
    $this->date = app(Clock::class)->localDate();

    $deluxe = RoomType::query()->where('name', 'Deluxe')->firstOrFail();
    $hold = fn (string $name): Stay => app(HoldRoom::class)
        ->handle(Hotel::user('kiosk-gensan-1'), $deluxe->id, StayKind::Hourly, 6, $name, '09175550142', (string) Str::uuid());

    // Came back and checked in, then checked out.
    $out = $hold('Carlo Dumandan');
    $this->travelClock(4);
    $out = app(ConfirmKioskHold::class)->handle(Hotel::frontdesk(), $out, PaymentMethod::Cash, (string) Str::uuid(), Money::ofCentavos(100000));
    app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $out->fresh());

    // Came back and still in the room.
    $in = $hold('Mila Sarmiento');
    $this->travelClock(2);
    app(ConfirmKioskHold::class)->handle(Hotel::frontdesk(), $in, PaymentMethod::Cash, (string) Str::uuid(), Money::ofCentavos(100000));

    // Released by the desk, expired, and one still held.
    app(ReleaseKioskHold::class)->handle(Hotel::frontdesk(), $hold('Jun Abellana'));
    $hold('Nene Palma');
    $this->travelClock(11);
    app(HoldExpiry::class)->expireDue();
    $hold('Toto Alcantara');
});

it('lists every kiosk hold of the day with what became of it', function (): void {
    $report = app(ReportService::class)->kioskHistory(Hotel::branch()->id, $this->date);

    expect($report['total'])->toBe(5)
        ->and($report['counts'])->toBe(['held' => 1, 'checked_in' => 1, 'checked_out' => 1, 'expired' => 1, 'released' => 1])
        ->and($report['came_back'])->toBe(2)
        ->and($report['came_back_pct'])->toBe(40)
        ->and($report['rows'][0]['guest'])->toBe('Toto Alcantara');

    $carlo = collect($report['rows'])->firstWhere('guest', 'Carlo Dumandan');
    expect($carlo['outcome'])->toBe('checked_out')
        ->and($carlo['wait_minutes'])->toBe(4)
        ->and($carlo['checked_out_at'])->not->toBeNull();
});

it('filters by outcome and reaches past days with overall', function (): void {
    $expired = app(ReportService::class)->kioskHistory(Hotel::branch()->id, $this->date, 'day', 'expired');
    expect($expired['rows'])->toHaveCount(1)->and($expired['rows'][0]['guest'])->toBe('Nene Palma');

    $this->travelClock(60 * 24 * 3);
    $service = app(ReportService::class);
    expect($service->kioskHistory(Hotel::branch()->id, app(Clock::class)->localDate())['total'])->toBe(0)
        ->and($service->kioskHistory(Hotel::branch()->id, app(Clock::class)->localDate(), 'overall')['total'])->toBe(5)
        ->and($service->kioskHistory(Hotel::branch()->id, app(Clock::class)->localDate(), 'month')['total'])->toBe(5);
});

it('lists checkouts asked for at the kiosk', function (): void {
    Stay::query()->withoutGlobalScopes()->where('guest_name', 'Mila Sarmiento')->update(['checkout_requested_at' => '2026-11-12 01:10:00']);

    $report = app(ReportService::class)->kioskHistory(Hotel::branch()->id, $this->date);
    expect($report['checkouts'])->toHaveCount(1)
        ->and($report['checkouts'][0]['guest'])->toBe('Mila Sarmiento')
        ->and($report['checkouts'][0]['checked_out_at'])->toBeNull();
});

it('opens for admin and supervisor with a CSV, and for no other role', function (): void {
    foreach (['ramil.ortega', 'carol.villanueva'] as $who) {
        $this->actingAs(Hotel::user($who))->get(route('reports.kiosk', ['date' => $this->date, 'range' => 'week']))
            ->assertOk()
            ->assertInertia(fn (Assert $page) => $page->component('Reports/Kiosk')->where('report.total', 5));
    }

    $this->actingAs(Hotel::supervisor())->get(route('reports.kiosk', ['range' => 'overall', 'outcome' => 'expired']))
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->where('report.range', 'overall')->where('report.total', 5)->has('report.rows', 1));
    $this->actingAs(Hotel::user('ramil.ortega'))->get(route('reports.guests', ['range' => 'overall']))->assertSessionHasErrors('range');

    $csv = $this->actingAs(Hotel::user('ramil.ortega'))->get(route('reports.kiosk', ['date' => $this->date, 'export' => 'csv']));
    $csv->assertOk();
    expect($csv->streamedContent())->toContain('Carlo Dumandan')->toContain('Checked out');

    $this->actingAs(Hotel::frontdesk())->get(route('reports.kiosk'))->assertForbidden();
    $this->actingAs(Hotel::user('ramon.alvarez'))->get(route('reports.kiosk'))->assertForbidden();
});
