<?php

declare(strict_types=1);

use Database\Seeders\DatabaseSeeder;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| Where "Z-report" leads (the menu link /reports/z and the report hub's card) when the branch has
| no closed shift yet: the open shift's Z-report preview, unless the reader may not see that
| preview (a supervisor who recorded money on it, rule 9), and the shifts list only when there is
| no shift at all. With a closed shift it is that shift's Z-report (ReportControllerTest).
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM Manila
    $this->backoffice = Hotel::user('grace.tolentino');
});

it('sends Z-report to the shifts list when the branch has no shift at all', function (): void {
    $this->actingAs($this->backoffice)->get('/reports/z')->assertRedirect('/reports/shifts');
    $this->actingAs($this->backoffice)->get('/reports')->assertOk()->assertInertia(fn (Assert $page) => $page
        ->where('latest_shift_id', null)
        ->where('latest_is_preview', false));
});

it('sends Z-report to the open shift preview when no shift is closed yet', function (): void {
    $open = Hotel::openShift();

    $this->actingAs($this->backoffice)->get('/reports/z')->assertRedirect("/reports/shifts/{$open->id}/z");
    $this->actingAs($this->backoffice)->get('/reports')->assertOk()->assertInertia(fn (Assert $page) => $page
        ->where('latest_shift_id', $open->id)
        ->where('latest_is_preview', true));
    $this->actingAs($this->backoffice)->get("/reports/shifts/{$open->id}/z")->assertOk();
});

it('keeps a supervisor who recorded money on the open shift away from its preview', function (): void {
    $open = Hotel::openShift();
    $carol = Hotel::supervisor();
    $this->actingAs($carol)->get('/reports/z')->assertRedirect("/reports/shifts/{$open->id}/z");

    // Carol takes a payment on the open shift: the preview (expected cash) is no longer hers to see.
    $this->travelClock(10);
    Hotel::checkIn('207', 6, by: $carol, guest: 'Test Guest');

    $this->actingAs($carol)->get('/reports/z')->assertRedirect('/reports/shifts');
    $this->actingAs($carol)->get('/reports')->assertOk()->assertInertia(fn (Assert $page) => $page
        ->where('latest_shift_id', null)
        ->where('latest_is_preview', false));
});
