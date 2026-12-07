<?php

declare(strict_types=1);

use App\Actions\Housekeeping\FinishCleaning;
use App\Actions\Housekeeping\GoOffDuty;
use App\Actions\Housekeeping\GoOnDuty;
use App\Actions\Housekeeping\StartCleaning;
use App\Actions\Stays\CheckOutGuest;
use App\Enums\CleaningResult;
use App\Enums\DutyEndReason;
use App\Models\CleaningTask;
use App\Services\ReportService;
use Database\Seeders\DatabaseSeeder;
use Inertia\Testing\AssertableInertia as Assert;
use Tests\Support\Hotel;

/*
| Housekeeping report, Calendar and Duty views and the clean times (Gab, 2026-12-07): a week of
| roomboys with their on-duty time and cleans per day, the duty log over a range, and how long
| rooms took by room type. Read-only through ReportService.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-11 00:00:00'); // Wed 11 Nov, 8:00 AM Manila
    Hotel::openShift();
    $this->dodong = Hotel::user('dodong.lumayag');

    // On duty 8:00 AM; one room cleaned in 25 minutes; off duty 4:30 PM.
    app(GoOnDuty::class)->handle($this->dodong);
    $stay = Hotel::checkIn('101', 6);
    app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $stay->fresh());
    $task = CleaningTask::query()->where('stay_id', $stay->id)->firstOrFail();
    $this->travelClock(5);
    app(StartCleaning::class)->handle($this->dodong, $task);
    $this->travelClock(25);
    app(FinishCleaning::class)->handle($this->dodong, $task->fresh(), CleaningResult::Ready);
    $this->travelClock(8 * 60);
    app(GoOffDuty::class)->handle($this->dodong, $this->dodong, DutyEndReason::Roomboy);
});

it('shows a week of roomboys with their on-duty time and cleans each day', function (): void {
    $week = app(ReportService::class)->housekeepingWeek(Hotel::branch()->id, '2026-11-11');

    expect($week['range'])->toBe(['from' => '2026-11-09', 'to' => '2026-11-15'])
        ->and($week['previous'])->toBe('2026-11-02');

    $row = collect($week['rows'])->firstWhere('name', 'Dodong Lumayag');
    $wednesday = collect($row['cells'])->firstWhere('date', '2026-11-11');

    expect($wednesday['duty']['minutes'])->toBe(510)
        ->and($wednesday['duty']['open'])->toBeFalse()
        ->and($wednesday['cleans'])->toBe(1)
        ->and($wednesday['average_minutes'])->toBe(25)
        ->and(collect($row['cells'])->firstWhere('date', '2026-11-10')['duty'])->toBeNull()
        ->and($row['duty_minutes'])->toBe(510)
        ->and(collect($week['rows'])->pluck('name')->all())->toContain('Joy Pacaña');
});

it('logs every duty session with its hours, how it ended and the rooms cleaned during it', function (): void {
    $log = app(ReportService::class)->dutyLog(Hotel::branch()->id, '2026-11-11', 'week');

    expect($log['rows'])->toHaveCount(1)
        ->and($log['rows'][0]['minutes'])->toBe(510)
        ->and($log['rows'][0]['ended'])->toBe('Went off duty')
        ->and($log['rows'][0]['cleans'])->toBe(1)
        ->and($log['people'][0])->toMatchArray(['name' => 'Dodong Lumayag', 'sessions' => 1, 'minutes' => 510, 'cleans' => 1])
        ->and(app(ReportService::class)->dutyLog(Hotel::branch()->id, '2026-11-12', 'day')['rows'])->toBe([]);
});

it('adds clean time by room type, the slowest cleans and who was on duty to the day list', function (): void {
    $day = app(ReportService::class)->housekeeping(Hotel::branch()->id, '2026-11-11');

    expect($day['by_type'])->toBe([['type' => 'Standard', 'cleans' => 1, 'average_minutes' => 25, 'longest_minutes' => 25]])
        ->and($day['slowest'][0])->toMatchArray(['room' => '101', 'minutes' => 25, 'by' => 'Dodong Lumayag'])
        ->and($day['duty'][0])->toMatchArray(['name' => 'Dodong Lumayag', 'minutes' => 510]);
});

it('serves the three views, the duty CSV, and refuses the front desk', function (): void {
    $supervisor = Hotel::supervisor();

    $this->actingAs($supervisor)->get(route('reports.housekeeping', ['view' => 'calendar', 'week' => '2026-11-11']))
        ->assertOk()->assertInertia(fn (Assert $p) => $p->component('Reports/Housekeeping')->where('view', 'calendar')->where('calendar.range.from', '2026-11-09'));
    $this->actingAs($supervisor)->get(route('reports.housekeeping', ['view' => 'duty', 'range' => 'overall']))
        ->assertOk()->assertInertia(fn (Assert $p) => $p->where('view', 'duty')->has('duty.rows', 1));
    $this->actingAs($supervisor)->get(route('reports.housekeeping', ['date' => '2026-11-11']))
        ->assertOk()->assertInertia(fn (Assert $p) => $p->where('view', 'list')->has('report.by_type', 1));

    $csv = $this->actingAs($supervisor)->get(route('reports.housekeeping', ['view' => 'duty', 'range' => 'week', 'date' => '2026-11-11', 'export' => 'csv']));
    $csv->assertOk();
    expect($csv->streamedContent())->toContain('Dodong Lumayag')->toContain('Went off duty');

    $this->actingAs(Hotel::frontdesk())->get(route('reports.housekeeping', ['view' => 'calendar']))->assertForbidden();
});
