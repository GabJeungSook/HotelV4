<?php

declare(strict_types=1);

namespace App\Services\Reports;

use App\Enums\CleaningStatus;
use App\Enums\Role;
use App\Models\CleaningTask;
use App\Models\DutySession;
use App\Models\User;
use App\Support\Clock;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;

/**
 * The Housekeeping report's calendar and duty views (Gab, 2026-12-07), beside the day list (41)
 * in DayReaders: a week of roomboys (days across, one row each: their on-duty time and their cleans
 * that day), the duty log (every on/off duty session over a day, week, month or overall), and how
 * long rooms took to clean (by room type and the slowest cleans). Days here are calendar days in
 * Manila, since duty and cleaning do not follow the front desk's shifts. Read-only.
 *
 * Used by ReportService only; relies on its clock.
 */
trait HousekeepingReaders
{
    /**
     * A week of roomboys, Monday to Sunday.
     *
     * @return array<string, mixed>
     */
    public function housekeepingWeek(int $branchId, ?string $week = null): array
    {
        $tz = Clock::displayTimezone();
        $today = $this->clock->localDate();
        $anchor = $week !== null && preg_match('/^\d{4}-\d{2}-\d{2}$/', $week) === 1 ? $week : $today;
        $monday = CarbonImmutable::parse($anchor, $tz)->startOfWeek(CarbonImmutable::MONDAY)->startOfDay();
        $from = $monday->utc();
        $to = $monday->addDays(7)->utc();
        $now = $this->clock->now();

        $sessions = DutySession::query()->withoutGlobalScopes()->where('branch_id', $branchId)
            ->where('started_at', '<', $to)->where(fn ($q) => $q->whereNull('ended_at')->orWhere('ended_at', '>', $from))
            ->orderBy('started_at')->get();
        $cleans = $this->doneCleans($branchId, $from, $to);
        $people = $this->housekeepersFor($branchId, $sessions->pluck('user_id')->merge($cleans->pluck('cleaned_by'))->all());

        $days = [];
        for ($i = 0; $i < 7; $i++) {
            $d = $monday->addDays($i);
            $days[] = ['date' => $d->toDateString(), 'label' => $d->format('D j'), 'today' => $d->toDateString() === $today];
        }

        $rows = [];
        foreach ($people as $user) {
            $cells = [];
            $weekDuty = 0;
            $weekCleans = 0;
            foreach ($days as $day) {
                $dayStart = CarbonImmutable::parse($day['date'], $tz)->startOfDay()->utc();
                $dayEnd = $dayStart->addDay();
                $mine = $sessions->where('user_id', $user->id)->filter(fn (DutySession $s): bool => $s->started_at->lessThan($dayEnd) && ($s->ended_at ?? $now)->greaterThan($dayStart));
                $minutes = (int) $mine->sum(fn (DutySession $s): int => self::overlap($s->started_at, $s->ended_at ?? $now, $dayStart, $dayEnd));
                $done = $cleans->where('cleaned_by', $user->id)->filter(fn (CleaningTask $t): bool => $t->finished_at->greaterThanOrEqualTo($dayStart) && $t->finished_at->lessThan($dayEnd));
                $weekDuty += $minutes;
                $weekCleans += $done->count();

                $cells[] = [
                    'date' => $day['date'],
                    'duty' => $mine->isEmpty() ? null : [
                        'from' => $mine->min(fn (DutySession $s): string => $s->started_at->toIso8601String()),
                        'to' => $mine->contains(fn (DutySession $s): bool => $s->ended_at === null) ? null : $mine->max(fn (DutySession $s): string => (string) $s->ended_at?->toIso8601String()),
                        'minutes' => $minutes,
                        'sessions' => $mine->count(),
                        'open' => $mine->contains(fn (DutySession $s): bool => $s->ended_at === null),
                    ],
                    'cleans' => $done->count(),
                    'average_minutes' => self::average($done),
                    'late' => $done->where('is_late', true)->count(),
                ];
            }

            $rows[] = ['user_id' => $user->id, 'name' => $user->name, 'cells' => $cells, 'duty_minutes' => $weekDuty, 'cleans' => $weekCleans];
        }

        return [
            'range' => ['from' => $days[0]['date'], 'to' => $days[6]['date']],
            'previous' => $monday->subWeek()->toDateString(),
            'next' => $monday->addWeek()->toDateString(),
            'days' => $days,
            'rows' => $rows,
        ];
    }

    /**
     * The duty log: every on/off duty session that started in the day, week, month or overall,
     * newest first, with the hours and the rooms cleaned during it, and a total per roomboy.
     *
     * @return array<string, mixed>
     */
    public function dutyLog(int $branchId, string $date, string $range = 'day'): array
    {
        $tz = Clock::displayTimezone();
        $now = $this->clock->now();
        $query = DutySession::query()->withoutGlobalScopes()->where('branch_id', $branchId);

        if ($range === 'overall') {
            $first = (clone $query)->min('started_at');
            $from = $first === null ? $this->clock->localDate() : CarbonImmutable::parse((string) $first, 'UTC')->setTimezone($tz)->toDateString();
            $to = $this->clock->localDate();
        } else {
            $days = BusinessDay::range($date, $range);
            [$from, $to] = [$days[0], (string) end($days)];
            $query->whereBetween('started_at', [CarbonImmutable::parse($from, $tz)->startOfDay()->utc(), CarbonImmutable::parse($to, $tz)->addDay()->startOfDay()->utc()]);
        }

        $sessions = $query->with('user')->orderByDesc('started_at')->get();
        $names = User::query()->withoutGlobalScopes()->whereIn('id', $sessions->pluck('ended_by')->filter()->unique())->pluck('name', 'id');
        $cleans = $sessions->isEmpty() ? collect() : $this->doneCleans($branchId, $sessions->min('started_at'), $now)->whereIn('cleaned_by', $sessions->pluck('user_id')->unique());

        $rows = [];
        $people = [];
        foreach ($sessions as $s) {
            $end = $s->ended_at ?? $now;
            $minutes = intdiv($end->getTimestamp() - $s->started_at->getTimestamp(), 60);
            $done = $cleans->where('cleaned_by', $s->user_id)->filter(fn (CleaningTask $t): bool => $t->finished_at->greaterThanOrEqualTo($s->started_at) && $t->finished_at->lessThanOrEqualTo($end))->count();
            $rows[] = [
                'id' => $s->id,
                'name' => $s->user->name ?? '',
                'started_at' => $s->started_at->toIso8601String(),
                'ended_at' => $s->ended_at?->toIso8601String(),
                'minutes' => $minutes,
                'ended' => $s->end_reason === null ? null : $s->end_reason->label().($s->ended_by !== null && isset($names[$s->ended_by]) ? " ({$names[$s->ended_by]})" : ''),
                'reason' => $s->end_reason?->value,
                'cleans' => $done,
            ];
            $people[$s->user_id] ??= ['name' => $s->user->name ?? '', 'sessions' => 0, 'minutes' => 0, 'cleans' => 0];
            $people[$s->user_id]['sessions']++;
            $people[$s->user_id]['minutes'] += $minutes;
            $people[$s->user_id]['cleans'] += $done;
        }

        $people = array_values($people);
        usort($people, static fn (array $a, array $b): int => strcmp($a['name'], $b['name']));

        return ['date' => $date, 'range' => $range, 'from' => $from, 'to' => $to, 'rows' => $rows, 'people' => $people];
    }

    /**
     * The duty sessions that overlap a window (the day list), earliest first.
     *
     * @return list<array<string, mixed>>
     */
    private function dutyInWindow(int $branchId, CarbonImmutable $start, CarbonImmutable $end): array
    {
        $now = $this->clock->now();
        $sessions = DutySession::query()->withoutGlobalScopes()->with('user')->where('branch_id', $branchId)
            ->where('started_at', '<', $end)->where(fn ($q) => $q->whereNull('ended_at')->orWhere('ended_at', '>', $start))
            ->orderBy('started_at')->get();

        return $sessions->map(fn (DutySession $s): array => [
            'name' => $s->user->name ?? '',
            'started_at' => $s->started_at->toIso8601String(),
            'ended_at' => $s->ended_at?->toIso8601String(),
            'minutes' => intdiv(($s->ended_at ?? $now)->getTimestamp() - $s->started_at->getTimestamp(), 60),
            'ended' => $s->end_reason?->label(),
        ])->values()->all();
    }

    /**
     * How long rooms took to clean in a window: per room type (cleans, average, longest) and the
     * five slowest cleans.
     *
     * @param  Collection<int, CleaningTask>  $tasks  done cleans with room.roomType and cleaner loaded
     * @return array{by_type: list<array<string, mixed>>, slowest: list<array<string, mixed>>}
     */
    private function cleanTimes(Collection $tasks): array
    {
        $timed = $tasks->filter(fn (CleaningTask $t): bool => $t->started_at !== null);
        $byType = [];
        foreach ($timed->groupBy(fn (CleaningTask $t): string => $t->room?->roomType->name ?? '—') as $type => $group) {
            $byType[] = [
                'type' => (string) $type,
                'cleans' => $group->count(),
                'average_minutes' => self::average($group),
                'longest_minutes' => (int) $group->max(fn (CleaningTask $t): int => self::minutes($t)),
            ];
        }
        usort($byType, static fn (array $a, array $b): int => strcmp($a['type'], $b['type']));

        $slowest = $timed->sortByDesc(fn (CleaningTask $t): int => self::minutes($t))->take(5)->map(fn (CleaningTask $t): array => [
            'room' => $t->room->number ?? '',
            'type' => $t->room?->roomType->name ?? '',
            'by' => $t->cleaner->name ?? '',
            'minutes' => self::minutes($t),
            'ready' => $t->finished_at?->toIso8601String(),
            'late' => (bool) $t->is_late,
        ])->values()->all();

        return ['by_type' => $byType, 'slowest' => $slowest];
    }

    /** @return Collection<int, CleaningTask> */
    private function doneCleans(int $branchId, CarbonImmutable $from, CarbonImmutable $to): Collection
    {
        return CleaningTask::query()->withoutGlobalScopes()
            ->where('branch_id', $branchId)->where('status', CleaningStatus::Done)
            ->whereBetween('finished_at', [$from, $to])->get();
    }

    /**
     * The branch's active housekeepers, plus anyone else who was on duty or cleaned in the period.
     *
     * @param  list<mixed>  $alsoIds
     * @return Collection<int, User>
     */
    private function housekeepersFor(int $branchId, array $alsoIds): Collection
    {
        return User::query()->withoutGlobalScopes()
            ->where(fn ($q) => $q->where(fn ($q) => $q->where('branch_id', $branchId)->where('role', Role::Housekeeper)->where('is_active', true))
                ->orWhereIn('id', array_values(array_unique(array_filter($alsoIds)))))
            ->orderBy('name')->get();
    }

    private static function minutes(CleaningTask $t): int
    {
        return $t->started_at === null || $t->finished_at === null ? 0 : intdiv($t->finished_at->getTimestamp() - $t->started_at->getTimestamp(), 60);
    }

    /** @param  Collection<int, CleaningTask>  $tasks */
    private static function average(Collection $tasks): int
    {
        $timed = $tasks->filter(fn (CleaningTask $t): bool => $t->started_at !== null);

        return $timed->isEmpty() ? 0 : (int) round($timed->sum(fn (CleaningTask $t): int => self::minutes($t)) / $timed->count());
    }

    /** Minutes of [a, b) that fall inside [from, to). */
    private static function overlap(CarbonImmutable $a, CarbonImmutable $b, CarbonImmutable $from, CarbonImmutable $to): int
    {
        $start = max($a->getTimestamp(), $from->getTimestamp());
        $end = min($b->getTimestamp(), $to->getTimestamp());

        return $end > $start ? intdiv($end - $start, 60) : 0;
    }
}
