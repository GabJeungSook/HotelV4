<?php

declare(strict_types=1);

use App\Actions\Housekeeping\GoOffDuty;
use App\Actions\Housekeeping\GoOnDuty;
use App\Actions\Housekeeping\StartCleaning;
use App\Actions\Stays\CheckOutGuest;
use App\Enums\DutyEndReason;
use App\Exceptions\ActionRefused;
use App\Models\CleaningTask;
use App\Models\DutySession;
use App\Queries\ChatQuery;
use App\Queries\CleaningQuery;
use App\Support\Presence;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Facades\Artisan;
use Laravel\Sanctum\Sanctum;
use Tests\Support\Hotel;

/*
| Roomboy on/off duty (Gab, 2026-12-07): the switch, who may end it, the 12-hour auto-off, the
| queue rules (only on-duty roomboys count and may start), the phone's pulse, and the status the
| desk sees in the chat (online / on duty but unreachable / off duty).
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM Manila
    Hotel::openShift();
    $this->dodong = Hotel::user('dodong.lumayag'); // floors 1–2
    $this->joy = Hotel::user('joy.pacana');        // floors 2–3
    $this->leave = function (string $room): CleaningTask {
        $stay = Hotel::checkIn($room, 6);
        app(CheckOutGuest::class)->handle(Hotel::frontdesk(), $stay->fresh());

        return CleaningTask::query()->where('stay_id', $stay->id)->firstOrFail();
    };
});

it('goes on duty once, even on a double tap, and off again', function (): void {
    $first = app(GoOnDuty::class)->handle($this->dodong);
    $again = app(GoOnDuty::class)->handle($this->dodong);

    expect($again->id)->toBe($first->id)
        ->and(DutySession::query()->where('user_id', $this->dodong->id)->count())->toBe(1);

    $this->travelClock(30);
    $ended = app(GoOffDuty::class)->handle($this->dodong, $this->dodong, DutyEndReason::Roomboy);

    expect($ended?->end_reason)->toBe(DutyEndReason::Roomboy)
        ->and($ended?->ended_at?->toDateTimeString())->toBe('2026-11-12 01:30:00')
        ->and(app(GoOffDuty::class)->handle($this->dodong, $this->dodong, DutyEndReason::Roomboy))->toBeNull();
});

it('keeps an off-duty roomboy from starting a room, and lets them once on duty', function (): void {
    $task = ($this->leave)('101');

    expect(fn () => app(StartCleaning::class)->handle($this->dodong, $task))->toThrow(ActionRefused::class, 'Go on duty first.')
        ->and(app(CleaningQuery::class)->queue($this->dodong)['tasks'][0]['startable'])->toBeFalse()
        ->and(app(CleaningQuery::class)->queue($this->dodong)['tasks'][0]['next_in_line'])->toBeFalse();

    app(GoOnDuty::class)->handle($this->dodong);

    expect(app(StartCleaning::class)->handle($this->dodong, $task)->cleaned_by)->toBe($this->dodong->id);
});

it('counts only on-duty, connected roomboys for Next in line', function (): void {
    ($this->leave)('201');
    ($this->leave)('202');
    app(GoOnDuty::class)->handle($this->dodong);
    app(Presence::class)->touch($this->dodong);
    app(Presence::class)->touch($this->joy); // app open on floor 2, but off duty

    expect(app(CleaningQuery::class)->online($this->dodong))->toBe(1);

    app(GoOnDuty::class)->handle($this->joy);

    expect(app(CleaningQuery::class)->online($this->dodong))->toBe(2)
        ->and(app(CleaningQuery::class)->startableIds($this->dodong))->toHaveCount(2);
});

it('will not let a roomboy go off duty in the middle of a room, but the desk can', function (): void {
    $task = ($this->leave)('101');
    app(GoOnDuty::class)->handle($this->dodong);
    app(StartCleaning::class)->handle($this->dodong, $task);

    expect(fn () => app(GoOffDuty::class)->handle($this->dodong, $this->dodong, DutyEndReason::Roomboy))
        ->toThrow(ActionRefused::class, 'Finish the room you are cleaning first.');

    $ended = app(GoOffDuty::class)->handle(Hotel::frontdesk(), $this->dodong, DutyEndReason::Desk);
    expect($ended?->ended_by)->toBe(Hotel::frontdesk()->id);
});

it('lets only the desk and supervisors of the branch set someone else off duty', function (): void {
    app(GoOnDuty::class)->handle($this->dodong);

    expect(fn () => app(GoOffDuty::class)->handle($this->joy, $this->dodong, DutyEndReason::Desk))->toThrow(ActionRefused::class)
        ->and(fn () => app(GoOffDuty::class)->handle($this->joy, $this->dodong, DutyEndReason::Roomboy))->toThrow(ActionRefused::class)
        ->and(fn () => app(GoOffDuty::class)->handle(Hotel::user('ramil.ortega'), $this->dodong, DutyEndReason::Desk))->toThrow(ActionRefused::class)
        ->and(app(GoOffDuty::class)->handle(Hotel::supervisor(), $this->dodong, DutyEndReason::Desk))->not->toBeNull();
});

it('sets a roomboy off duty after 12 hours', function (): void {
    app(GoOnDuty::class)->handle($this->dodong);
    $this->travelClock(11 * 60 + 59);
    Artisan::call('homi:end-long-duty');
    expect(app(CleaningQuery::class)->onDuty($this->dodong))->toBeTrue();

    $this->travelClock(1);
    Artisan::call('homi:end-long-duty');

    $session = DutySession::query()->where('user_id', $this->dodong->id)->firstOrFail();
    expect($session->end_reason)->toBe(DutyEndReason::Auto)
        ->and($session->ended_by)->toBeNull();
});

it('shows the desk each roomboy as online, on duty but unreachable, or off duty', function (): void {
    app(GoOnDuty::class)->handle($this->dodong);
    app(Presence::class)->touch($this->dodong);

    $status = fn (): array => collect(app(ChatQuery::class)->threads(Hotel::frontdesk()))
        ->filter(fn (array $t): bool => isset($t['presence']))->mapWithKeys(fn (array $t): array => [$t['title'] => $t['presence']['state']])->all();

    expect($status())->toMatchArray(['Dodong Lumayag' => 'online', 'Joy Pacaña' => 'off']);

    $this->travelClock(3);
    expect($status()['Dodong Lumayag'])->toBe('unreachable');
});

it('sets a roomboy off duty from the desk chat', function (): void {
    app(GoOnDuty::class)->handle($this->dodong);

    $this->actingAs(Hotel::frontdesk())->postJson(route('chat.off-duty', ChatQuery::direct($this->dodong->id)))
        ->assertOk()
        ->assertJsonPath('message', 'Dodong Lumayag is off duty.');

    expect(app(CleaningQuery::class)->onDuty($this->dodong))->toBeFalse();
    $this->actingAs($this->joy)->postJson(route('chat.off-duty', ChatQuery::direct($this->dodong->id)))->assertForbidden();
});

it('answers the phone pulse with duty, the newest room, what can be started and the chat', function (): void {
    Sanctum::actingAs($this->dodong, ['housekeeper']);
    $this->postJson('/api/housekeeping/duty', ['on' => true])->assertOk();
    $task = ($this->leave)('102');

    $pulse = $this->getJson('/api/housekeeping/pulse')->assertOk();

    expect($pulse->json('on_duty'))->toBeTrue()
        ->and($pulse->json('queue.newest_id'))->toBe($task->id)
        ->and($pulse->json('queue.newest_room'))->toBe('102')
        ->and($pulse->json('queue.startable_rooms'))->toBe(['102'])
        ->and($pulse->json('chat'))->toHaveKeys(['unread', 'latest'])
        ->and($pulse->json('pulse_seconds'))->toBe(30);

    app(GoOffDuty::class)->handle(Hotel::frontdesk(), $this->dodong, DutyEndReason::Desk);
    $off = $this->getJson('/api/housekeeping/pulse')->assertOk();

    expect($off->json('on_duty'))->toBeFalse()
        ->and($off->json('ended.reason'))->toBe('desk')
        ->and($off->json('queue.startable_rooms'))->toBe([]);
});
