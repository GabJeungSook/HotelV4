<?php

declare(strict_types=1);

use App\Actions\Stays\ReserveRoom;
use App\Enums\RoomStatus;
use App\Enums\StayKind;
use App\Http\Middleware\EnsureDeviceKey;
use App\Models\Room;
use App\Models\RoomType;
use App\Models\Stay;
use App\Queries\ReservationScreenQuery;
use App\Queries\RoomQuery;
use App\Support\Clock;
use Carbon\CarbonImmutable;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Str;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| Seeing availability before reserving: the room schedule (in-house, hold, reserved, maintenance),
| the free/busy rooms on the live check of 58 with the reason a room is busy, and the month
| calendar of free rooms per type. The one rule that matters: what these screens call free is
| exactly what ReserveRoom accepts — the tests compare them room by room and day by day.
| Deluxe overnight ₱950, check-out 12:00 PM.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // Thu 12 Nov, 9:00 AM in Manila
    Hotel::openShift();
    $this->actingAs(Hotel::frontdesk())->withUnencryptedCookie(EnsureDeviceKey::COOKIE, (string) Str::uuid());
    $this->deluxe = RoomType::query()->where('name', 'Deluxe')->firstOrFail();
    $this->reserve = fn (?string $room, string $arrival, int $nights = 1, string $name = 'Maria Lourdes Fajardo'): Stay => app(ReserveRoom::class)->handle(
        Hotel::frontdesk(), $name, null, $this->deluxe, $room === null ? null : Hotel::room($room), StayKind::Overnight, $nights,
        CarbonImmutable::parse($arrival), (string) Str::uuid(),
    );
    // Thu 13 Nov 2:00 PM → Sat 15 Nov 12:00 PM on 214; an "any Deluxe" for Fri 14; 201 in house now; 205 under maintenance.
    ($this->reserve)('214', '2026-11-13 06:00:00', 2);
    ($this->reserve)(null, '2026-11-14 06:00:00', 1, 'Jose Rizal Mercado');
    Hotel::checkIn('201', 12, guest: 'Andres Bonifacio');
    Hotel::room('205')->forceFill(['status' => RoomStatus::Maintenance])->save();
});

it('lists each room of a type with its bookings over a window', function (): void {
    $schedule = app(RoomQuery::class)->schedule(Hotel::branch()->id, $this->deluxe->id, CarbonImmutable::parse('2026-11-12 16:00:00'), CarbonImmutable::parse('2026-11-16 16:00:00'));
    $rooms = collect($schedule['rooms'])->keyBy('number');

    expect($rooms['214']['blocks'])->toHaveCount(1)
        ->and($rooms['214']['blocks'][0])->toMatchArray(['kind' => 'reserved', 'guest' => 'Maria Lourdes Fajardo'])
        ->and($rooms['201']['blocks'][0]['kind'])->toBe('in_house')
        ->and($rooms['205']['maintenance'])->toBeTrue()
        ->and($rooms['202']['blocks'])->toBe([])
        ->and($schedule['any'])->toHaveCount(1)
        ->and($schedule['any'][0]['guest'])->toBe('Jose Rizal Mercado');
});

it('shows on the live check which rooms are free for the stay and why the others are not', function (): void {
    $this->get('/reservations/create?'.http_build_query([
        'room_type_id' => $this->deluxe->id, 'kind' => 'overnight', 'quantity' => 1, 'arrival_date' => '2026-11-13', 'arrival_time' => '14:00',
    ]))->assertOk()->assertInertia(fn (Assert $page) => $page
        ->component('Reservations/Create')
        ->where('quote.rooms', fn ($rooms) => collect($rooms)->firstWhere('number', '214')['free'] === false
            && str_contains((string) collect($rooms)->firstWhere('number', '214')['conflict'], 'Maria Lourdes Fajardo')
            && collect($rooms)->firstWhere('number', '205')['conflict'] === 'Under maintenance'
            && collect($rooms)->firstWhere('number', '202')['free'] === true)
        ->has('quote.window', 2)
        ->has('quote.stay', 2));
});

it('calls a room free on the live check exactly when ReserveRoom would accept it', function (): void {
    $arrival = CarbonImmutable::parse('2026-11-13 06:00:00'); // 2:00 PM Manila
    $until = CarbonImmutable::parse('2026-11-14 04:00:00'); // check-out 12:00 PM
    $rooms = app(ReservationScreenQuery::class)->quote(Hotel::branch(), $this->deluxe->id, null, StayKind::Overnight, 1, $arrival)['rooms'];

    foreach ($rooms as $r) {
        $room = Room::query()->findOrFail($r['id']);
        expect($r['free'])->toBe(app(RoomQuery::class)->reservableFor($room, $arrival, $until), "Room {$room->number}");
    }
});

it('shows a month of free rooms per type, matching the count the save check uses', function (): void {
    $this->get('/reservations/calendar?month=2026-11')->assertOk()->assertInertia(function (Assert $page): void {
        $page->component('Reservations/Calendar')->where('month', '2026-11')->has('types', 3);
        $days = collect($page->toArray()['props']['days'])->keyBy('date');

        expect($days['2026-11-11']['free'])->toBeNull(); // past: nothing to offer

        $rooms = app(RoomQuery::class);
        $branch = Hotel::branch()->id;
        foreach (['2026-11-12', '2026-11-13', '2026-11-14', '2026-11-15', '2026-11-20'] as $date) {
            $from = CarbonImmutable::parse($date, Clock::displayTimezone())->startOfDay()->utc();
            $from = $from->lessThan(app(Clock::class)->now()) ? app(Clock::class)->now() : $from;
            $to = CarbonImmutable::parse($date, Clock::displayTimezone())->addDay()->startOfDay()->utc();
            $expected = $rooms->freeForType($branch, $this->deluxe->id, $from, $to)->count() - $rooms->anyReservedCount($branch, $this->deluxe->id, $from, $to);

            expect($days[$date]['free'][$this->deluxe->id])->toBe(max(0, $expected), $date);
        }
    });
});

it('opens the new reservation form filled in from the calendar', function (): void {
    $this->get('/reservations/create?'.http_build_query(['arrival_date' => '2026-11-20', 'room_type_id' => $this->deluxe->id, 'room_id' => Hotel::room('203')->id]))
        ->assertOk()->assertInertia(fn (Assert $page) => $page
        ->where('prefill.arrival_date', '2026-11-20')
        ->where('prefill.room_type_id', $this->deluxe->id)
        ->where('prefill.room_id', Hotel::room('203')->id));
});
