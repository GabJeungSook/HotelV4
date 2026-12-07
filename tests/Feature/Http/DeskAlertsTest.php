<?php

declare(strict_types=1);

use Database\Seeders\DatabaseSeeder;
use Tests\Support\Hotel;

/*
| Desk alerts feed (JSON): the in-house rooms of the branch and their due-out times, for the chime
| and toast on every front desk page. Shift members only; no money.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00');
    Hotel::openShift();
});

it('lists the in-house rooms with their due-out times, soonest first, and no money', function (): void {
    Hotel::checkIn('205', 12, guest: 'Rico Manalastas');
    Hotel::checkIn('101', 6, guest: 'Lorna Fuentes');

    $response = $this->actingAs(Hotel::frontdesk())->getJson(route('desk.alerts'))->assertOk();

    expect($response->json('stays'))->toHaveCount(2)
        ->and($response->json('stays.0.room'))->toBe('101')
        ->and($response->json('stays.0.guest'))->toBe('Lorna Fuentes')
        ->and($response->json('stays.0.due_out_at'))->toBe('2026-11-12T07:00:00+00:00')
        ->and($response->json('warn_minutes'))->toBe(15)
        ->and($response->json('poll'))->toBe(30)
        ->and($response->json('now'))->toBe('2026-11-12T01:00:00+00:00');

    expect(array_keys($response->json('stays.0')))->toBe(['id', 'room', 'guest', 'due_out_at']);
});

it('is for the front desk on the open shift only', function (): void {
    $this->actingAs(Hotel::user('ramil.ortega'))->getJson(route('desk.alerts'))->assertForbidden();
    $this->actingAs(Hotel::user('dodong.lumayag'))->getJson(route('desk.alerts'))->assertForbidden();
});
