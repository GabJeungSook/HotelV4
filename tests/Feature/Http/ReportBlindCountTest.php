<?php

declare(strict_types=1);

use Database\Seeders\DatabaseSeeder;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| The supervisor's blind rule on the Daily drill-down (QA 2026-12-01). A supervisor who recorded
| money on the open shift may not see its expected cash (37 and 37b refuse them), but the daily
| report's drill listed that shift's cash rows. Its money drills now leave that shift out for
| them; back office still sees it.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM Manila, AM shift of 12 Nov
    Hotel::openShift();
    $this->travelClock(10);
    Hotel::checkIn('207', 6, by: Hotel::supervisor(), guest: 'Test Guest'); // Carol takes money on the open shift
});

it('leaves the open shift out of a supervisor drill once they have recorded money on it', function (): void {
    $drill = fn ($user) => $this->actingAs($user)->get('/reports/daily?date=2026-11-12&column=total&figure=cash_collected')
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->reloadOnly('ledger', fn (Assert $reload) => $reload->where('ledger.rows', fn ($rows) => $user->is(Hotel::supervisor())
            ? count($rows) === 0
            : count($rows) > 0)));

    $drill(Hotel::supervisor());
    $drill(Hotel::user('grace.tolentino')); // back office
});
