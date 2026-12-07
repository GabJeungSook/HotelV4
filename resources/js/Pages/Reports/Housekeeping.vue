<!-- Mockup 41 (List); Calendar and Duty are new views (Gab, 2026-12-07), in the style of Shift reports 37a -->
<script setup lang="ts">
import { Head } from '@inertiajs/vue3';
import { computed, ref, watch } from 'vue';
import DateNav from '@/Components/DateNav.vue';
import EmptyState from '@/Components/EmptyState.vue';
import ExportMenu from '@/Components/ExportMenu.vue';
import PageHeader from '@/Components/PageHeader.vue';
import PeriodSegments from '@/Components/PeriodSegments.vue';
import PersonPill from '@/Components/PersonPill.vue';
import StatusLabel from '@/Components/StatusLabel.vue';
import { formatDateRange, formatDateTime, formatDuration } from '@/Composables/useDateTime';
import { formatMoney } from '@/Composables/useMoney';
import { useReport } from '@/Composables/useReport';
import BackOfficeLayout from '@/Layouts/BackOfficeLayout.vue';

/**
 * Housekeeping report (41) with three views:
 *  - List: cleans, average time, late rooms and penalties per housekeeper, for a business day or one
 *    of its shifts, from cleaning_tasks; plus clean time by room type, the slowest cleans, and who was
 *    on duty. A room is late when it was ready after its deadline; each late clean carries one
 *    penalty, the room type's 6-hour rate fixed when it was finished (OD3). A report figure only.
 *  - Calendar (Gab, 2026-12-07): a week, days across and one row per roomboy, each day with their
 *    on-duty time and their cleans. A day opens the List for that date.
 *  - Duty (Gab, 2026-12-07): every on/off duty session over a day, week, month or overall.
 */
type View = 'list' | 'calendar' | 'duty';
type Range = 'day' | 'week' | 'month' | 'overall';

interface Report {
    date: string;
    shift_id: number | null;
    people: {
        user_id: number;
        name: string;
        floors: string;
        cleans: number;
        average_minutes: number;
        late: number;
        penalty: number;
        rooms: { room: string; ready: string | null; minutes: number; late: boolean; penalty: number | null }[];
    }[];
    total: { cleans: number; late: number; penalty: number };
    late: { id: number; room: string; guest_left: string; deadline: string; ready: string; late_minutes: number; by: string; penalty: number | null }[];
    by_type: { type: string; cleans: number; average_minutes: number; longest_minutes: number }[];
    slowest: { room: string; type: string; by: string; minutes: number; ready: string | null; late: boolean }[];
    duty: { name: string; started_at: string; ended_at: string | null; minutes: number; ended: string | null }[];
}

interface Calendar {
    range: { from: string; to: string };
    previous: string;
    next: string;
    days: { date: string; label: string; today: boolean }[];
    rows: {
        user_id: number;
        name: string;
        duty_minutes: number;
        cleans: number;
        cells: { date: string; duty: { from: string; to: string | null; minutes: number; sessions: number; open: boolean } | null; cleans: number; average_minutes: number; late: number }[];
    }[];
}

interface Duty {
    date: string;
    range: Range;
    from: string;
    to: string;
    rows: { id: number; name: string; started_at: string; ended_at: string | null; minutes: number; ended: string | null; reason: string | null; cleans: number }[];
    people: { name: string; sessions: number; minutes: number; cleans: number }[];
}

const props = defineProps<{
    view: View;
    report: Report | null;
    shifts: { id: number; label: string }[];
    calendar: Calendar | null;
    duty: Duty | null;
}>();

const r = useReport();
const view = ref<View>(props.view);
watch(view, (v) => r.go('reports.housekeeping', {}, { view: v === 'list' ? null : v }));

// List: a business day or one of its shifts.
const date = ref(props.report?.date ?? props.duty?.date ?? '');
const shift = ref<number | 'day'>(props.report?.shift_id ?? 'day');
watch(date, (d) => (view.value === 'duty' ? r.go('reports.housekeeping', {}, { view: 'duty', date: d, range: range.value }) : r.go('reports.housekeeping', {}, { date: d })));
watch(shift, (s) => r.go('reports.housekeeping', {}, s === 'day' ? { date: props.report?.date } : { shift: s }));

// Duty: a day, week, month or overall.
const range = ref<Range>(props.duty?.range ?? 'week');
watch(range, (rg) => r.go('reports.housekeeping', {}, { view: 'duty', date: date.value || null, range: rg }));

// Which housekeepers' room lists are expanded.
const expanded = ref(new Set<number>());
function toggle(id: number): void {
    const next = new Set(expanded.value);
    next.has(id) ? next.delete(id) : next.add(id);
    expanded.value = next;
}

const dayTitle = (d: string): string => formatDateTime(`${d}T12:00:00+08:00`, 'businessDate').replace(',', '');
const title = computed(() => {
    if (props.calendar) {
        return `Housekeeping · week of ${formatDateRange(`${props.calendar.range.from}T12:00:00+08:00`, `${props.calendar.range.to}T12:00:00+08:00`)}`;
    }

    if (props.duty) {
        return props.duty.range === 'overall' ? 'Housekeeping · duty, overall' : `Housekeeping · duty ${props.duty.from === props.duty.to ? dayTitle(props.duty.from) : `${props.duty.from} to ${props.duty.to}`}`;
    }

    return `Housekeeping · ${dayTitle(props.report?.date ?? '')}`;
});
const scope = computed(() => [{ label: 'Whole day', value: 'day' as const }, ...props.shifts.map((s) => ({ label: s.label, value: s.id }))]);
const exportUrl = computed(() => {
    if (props.duty) {
        return route('reports.housekeeping', { view: 'duty', date: props.duty.date, range: props.duty.range, export: 'csv' });
    }

    return route('reports.housekeeping', { ...(props.report?.shift_id ? { shift: props.report.shift_id } : { date: props.report?.date }), export: 'csv' });
});

const time = (iso: string | null): string => (iso ? formatDateTime(iso, 'time') : '—');
const dayTime = (iso: string | null): string => (iso ? formatDateTime(iso, 'dayTime') : '—');
const hours = (minutes: number): string => (minutes < 60 ? `${minutes}m` : formatDuration(minutes));
const openDay = (d: string): void => r.go('reports.housekeeping', {}, { date: d });
const endTone = (reason: string | null): 'neutral' | 'warn' | 'ok' => (reason === null ? 'ok' : reason === 'roomboy' ? 'neutral' : 'warn');
</script>

<template>
    <BackOfficeLayout current="housekeeping-report" :title="title">
        <Head title="Housekeeping" />
        <PageHeader>
            <ExportMenu v-if="view !== 'calendar'" csv :print="false" @csv="r.download(exportUrl)" />
        </PageHeader>
        <div class="no-print mb-4 flex flex-wrap items-center gap-3">
            <PeriodSegments
                v-model="view"
                label="View"
                :items="[
                    { value: 'list', label: 'List' },
                    { value: 'calendar', label: 'Calendar' },
                    { value: 'duty', label: 'Duty' },
                ]"
            />
            <template v-if="view === 'list' && report">
                <DateNav v-model="date" />
                <USelect v-model="shift" :items="scope" value-key="value" class="w-40" aria-label="Day or shift" />
            </template>
            <div v-else-if="view === 'calendar' && calendar" class="flex h-8 items-center gap-1 rounded-control border border-default bg-default px-1 text-[12.5px] font-semibold whitespace-nowrap text-highlighted shadow-xs">
                <UButton color="neutral" variant="ghost" size="xs" icon="i-solar-alt-arrow-left-linear" aria-label="Previous week" @click="r.go('reports.housekeeping', {}, { view: 'calendar', week: calendar.previous })" />
                <span class="px-1">{{ formatDateRange(`${calendar.range.from}T12:00:00+08:00`, `${calendar.range.to}T12:00:00+08:00`) }}</span>
                <UButton color="neutral" variant="ghost" size="xs" icon="i-solar-alt-arrow-right-linear" aria-label="Next week" @click="r.go('reports.housekeeping', {}, { view: 'calendar', week: calendar.next })" />
            </div>
            <template v-else-if="view === 'duty' && duty">
                <DateNav v-if="range !== 'overall'" v-model="date" :step="range === 'month' ? 30 : range === 'week' ? 7 : 1" />
                <PeriodSegments
                    v-model="range"
                    label="Range"
                    :items="[
                        { value: 'day', label: 'Day' },
                        { value: 'week', label: 'Week' },
                        { value: 'month', label: 'Month' },
                        { value: 'overall', label: 'Overall' },
                    ]"
                />
            </template>
        </div>

        <!-- Calendar: a week of roomboys -->
        <section v-if="calendar" class="overflow-x-auto rounded-card border border-default bg-default p-4" data-housekeeping-calendar>
            <EmptyState v-if="calendar.rows.length === 0" title="No housekeepers" text="Add housekeepers in Admin → Users to see their week here." />
            <table v-else class="w-full min-w-[860px] table-fixed border-separate border-spacing-1 text-[12px]">
                <thead>
                    <tr>
                        <th class="w-40 px-2 py-1.5 text-left text-xs font-medium text-muted">Roomboy</th>
                        <th v-for="d in calendar.days" :key="d.date" class="px-2 py-1.5 text-left text-xs font-medium" :class="d.today ? 'text-primary' : 'text-muted'">{{ d.label }}</th>
                    </tr>
                </thead>
                <tbody>
                    <tr v-for="row in calendar.rows" :key="row.user_id">
                        <th class="px-2 py-1.5 text-left align-top font-normal">
                            <PersonPill :name="row.name" />
                            <p class="mt-1 text-[11.5px] text-muted">{{ row.duty_minutes ? hours(row.duty_minutes) : '0h' }} on duty · {{ row.cleans }} {{ row.cleans === 1 ? 'room' : 'rooms' }}</p>
                        </th>
                        <td v-for="c in row.cells" :key="c.date" class="align-top">
                            <button
                                v-if="c.duty || c.cleans"
                                type="button"
                                class="hm-focus flex h-full min-h-16 w-full flex-col gap-0.5 rounded-lg border px-2 py-1.5 text-left hover:bg-elevated"
                                :class="c.duty ? 'border-ok-line bg-ok-50' : 'border-default bg-muted'"
                                :aria-label="`${row.name}, ${c.date}: open the day`"
                                :data-cell="`${row.user_id}-${c.date}`"
                                @click="openDay(c.date)"
                            >
                                <template v-if="c.duty">
                                    <span class="flex items-center gap-1 font-semibold text-highlighted tabular">
                                        <span v-if="c.duty.open" class="size-1.5 shrink-0 rounded-full bg-(--hm-ok)" aria-label="On duty now" />
                                        {{ time(c.duty.from) }} – {{ c.duty.open ? 'now' : time(c.duty.to) }}
                                    </span>
                                    <span class="text-muted tabular">{{ hours(c.duty.minutes) }} on duty<template v-if="c.duty.sessions > 1"> · {{ c.duty.sessions }} times</template></span>
                                </template>
                                <span v-else class="text-muted">Not on duty</span>
                                <span v-if="c.cleans" class="text-default tabular">
                                    {{ c.cleans }} {{ c.cleans === 1 ? 'room' : 'rooms' }} · avg {{ c.average_minutes }}m<template v-if="c.late"> · <span class="font-semibold text-bad">{{ c.late }} late</span></template>
                                </span>
                            </button>
                            <span v-else class="block min-h-16 rounded-lg border border-dashed border-default" aria-hidden="true" />
                        </td>
                    </tr>
                </tbody>
            </table>
            <p v-if="calendar.rows.length" class="mt-2 px-1 text-[12px] text-muted">Green is time on duty; a dot means on duty now. Click a day to see its rooms.</p>
        </section>

        <!-- Duty: every on/off duty session -->
        <template v-else-if="duty">
            <div v-if="duty.people.length" class="mb-4 grid grid-cols-2 gap-3 md:grid-cols-4" data-duty-people>
                <div v-for="p in duty.people" :key="p.name" class="rounded-card border border-default bg-default px-4 py-3">
                    <PersonPill :name="p.name" />
                    <p class="mt-1.5 text-xl font-semibold text-highlighted tabular">{{ hours(p.minutes) }}</p>
                    <p class="text-xs text-muted">{{ p.sessions }} {{ p.sessions === 1 ? 'time' : 'times' }} on duty · {{ p.cleans }} {{ p.cleans === 1 ? 'room' : 'rooms' }}</p>
                </div>
            </div>
            <div class="overflow-x-auto rounded-card border border-default bg-default p-4">
                <EmptyState v-if="duty.rows.length === 0" title="No one went on duty" text="On and off duty times show here once roomboys use the switch on their phone." />
                <table v-else class="dtable" data-duty-log>
                    <thead>
                        <tr>
                            <th>Roomboy</th>
                            <th>On duty</th>
                            <th>Off duty</th>
                            <th class="text-right">Time</th>
                            <th>How it ended</th>
                            <th class="text-right">Rooms</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr v-for="d in duty.rows" :key="d.id">
                            <td><PersonPill :name="d.name" /></td>
                            <td class="whitespace-nowrap">{{ dayTime(d.started_at) }}</td>
                            <td class="whitespace-nowrap">{{ d.ended_at ? dayTime(d.ended_at) : '—' }}</td>
                            <td class="r tabular">{{ hours(d.minutes) }}</td>
                            <td><StatusLabel :tone="endTone(d.reason)" :label="d.ended ?? 'On duty now'" /></td>
                            <td class="r tabular">{{ d.cleans }}</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </template>

        <!-- List: one business day or shift -->
        <div v-else-if="report" class="print-a4">
            <div class="overflow-x-auto rounded-card border border-default bg-default p-4">
                <p v-if="report.people.length === 0" class="px-3 py-6 text-sm text-muted">No room was cleaned in this period.</p>
                <table v-else class="dtable">
                    <thead>
                        <tr>
                            <th>Housekeeper</th>
                            <th>Floors</th>
                            <th class="text-right">Cleans</th>
                            <th class="text-right">Average</th>
                            <th class="text-right">Late</th>
                            <th class="text-right">Penalty</th>
                        </tr>
                    </thead>
                    <tbody>
                        <template v-for="p in report.people" :key="p.user_id">
                            <tr>
                                <td>
                                    <button type="button" class="hm-focus inline-flex items-center gap-2 text-left" :aria-expanded="expanded.has(p.user_id)" @click="toggle(p.user_id)">
                                        <UIcon :name="expanded.has(p.user_id) ? 'i-solar-alt-arrow-down-linear' : 'i-solar-alt-arrow-right-linear'" class="size-3.5 shrink-0 text-faint" aria-hidden="true" />
                                        <PersonPill :name="p.name" />
                                    </button>
                                </td>
                                <td>{{ p.floors }}</td>
                                <td class="r">{{ p.cleans }}</td>
                                <td class="r">{{ p.average_minutes }} min</td>
                                <td class="r" :class="p.late ? '!text-bad' : ''">{{ p.late }}</td>
                                <td class="r num" :class="p.penalty ? '!text-bad font-semibold' : 'text-muted'">{{ p.penalty ? formatMoney(p.penalty) : '—' }}</td>
                            </tr>
                            <tr v-if="expanded.has(p.user_id)">
                                <td colspan="6" class="!py-0">
                                    <div class="flex flex-wrap gap-x-5 gap-y-1.5 rounded-lg bg-muted px-4 py-2.5 ps-7 text-[12.5px]">
                                        <span v-for="(room, i) in p.rooms" :key="i" class="inline-flex items-baseline gap-1.5">
                                            <span class="num font-medium" :class="room.late ? 'text-bad' : 'text-highlighted'">{{ room.room }}</span>
                                            <span class="text-muted">{{ room.ready ? formatDateTime(room.ready, 'time') : '—' }} · {{ room.minutes }}m</span>
                                        </span>
                                    </div>
                                </td>
                            </tr>
                        </template>
                    </tbody>
                    <tfoot v-if="report.people.length > 1">
                        <tr>
                            <td>Total</td>
                            <td></td>
                            <td class="r">{{ report.total.cleans }}</td>
                            <td></td>
                            <td class="r">{{ report.total.late }}</td>
                            <td class="r num" :class="report.total.penalty ? '!text-bad' : ''">{{ report.total.penalty ? formatMoney(report.total.penalty) : '—' }}</td>
                        </tr>
                    </tfoot>
                </table>
            </div>

            <div class="mt-5 grid gap-5 lg:grid-cols-2">
                <div>
                    <h5 class="mb-2 font-semibold text-highlighted">Clean time by room type</h5>
                    <div class="overflow-x-auto rounded-card border border-default bg-default p-4" data-by-type>
                        <p v-if="report.by_type.length === 0" class="px-3 py-6 text-sm text-muted">No timed cleans in this period.</p>
                        <table v-else class="dtable">
                            <thead>
                                <tr>
                                    <th>Room type</th>
                                    <th class="text-right">Cleans</th>
                                    <th class="text-right">Average</th>
                                    <th class="text-right">Longest</th>
                                </tr>
                            </thead>
                            <tbody>
                                <tr v-for="t in report.by_type" :key="t.type">
                                    <td>{{ t.type }}</td>
                                    <td class="r">{{ t.cleans }}</td>
                                    <td class="r">{{ t.average_minutes }} min</td>
                                    <td class="r">{{ t.longest_minutes }} min</td>
                                </tr>
                            </tbody>
                        </table>
                    </div>
                </div>
                <div>
                    <h5 class="mb-2 font-semibold text-highlighted">Slowest cleans</h5>
                    <div class="overflow-x-auto rounded-card border border-default bg-default p-4" data-slowest>
                        <p v-if="report.slowest.length === 0" class="px-3 py-6 text-sm text-muted">No timed cleans in this period.</p>
                        <table v-else class="dtable">
                            <thead>
                                <tr>
                                    <th>Room</th>
                                    <th>Housekeeper</th>
                                    <th>Ready</th>
                                    <th class="text-right">Took</th>
                                </tr>
                            </thead>
                            <tbody>
                                <tr v-for="(s, i) in report.slowest" :key="i">
                                    <td class="whitespace-nowrap"><span class="num" :class="s.late ? 'text-bad' : ''">{{ s.room }}</span> <span class="text-muted">· {{ s.type }}</span></td>
                                    <td><PersonPill v-if="s.by" :name="s.by" /></td>
                                    <td>{{ time(s.ready) }}</td>
                                    <td class="r">{{ hours(s.minutes) }}</td>
                                </tr>
                            </tbody>
                        </table>
                    </div>
                </div>
            </div>

            <h5 class="mt-5 mb-2 font-semibold text-highlighted">Late rooms</h5>
            <div class="overflow-x-auto rounded-card border border-default bg-default p-4">
                <p v-if="report.late.length === 0" class="px-3 py-6 text-sm text-muted">Every room was ready before its deadline.</p>
                <table v-else class="dtable">
                    <thead>
                        <tr>
                            <th>Room</th>
                            <th>Guest left</th>
                            <th>Deadline</th>
                            <th>Ready</th>
                            <th class="text-right">Late by</th>
                            <th>Housekeeper</th>
                            <th class="text-right">Penalty</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr v-for="l in report.late" :key="l.id">
                            <td class="num">{{ l.room }}</td>
                            <td>{{ formatDateTime(l.guest_left, 'time') }}</td>
                            <td>{{ formatDateTime(l.deadline, 'time') }}</td>
                            <td>{{ formatDateTime(l.ready, 'time') }}</td>
                            <td class="r">{{ l.late_minutes < 60 ? `${l.late_minutes} m` : formatDuration(l.late_minutes) }}</td>
                            <td><PersonPill v-if="l.by" :name="l.by" /><span v-else class="text-muted">—</span></td>
                            <td class="r num" :class="l.penalty ? '!text-bad' : 'text-muted'">{{ l.penalty ? formatMoney(l.penalty) : '—' }}</td>
                        </tr>
                    </tbody>
                </table>
                <p v-if="report.late.length" class="mt-2 px-1 text-[12px] text-muted">Each late room is a penalty of its room type's 6-hour rate, charged to the housekeeper who finished it.</p>
            </div>

            <h5 class="mt-5 mb-2 font-semibold text-highlighted">On duty</h5>
            <div class="overflow-x-auto rounded-card border border-default bg-default p-4" data-day-duty>
                <p v-if="report.duty.length === 0" class="px-3 py-6 text-sm text-muted">No one used the on-duty switch in this period.</p>
                <table v-else class="dtable">
                    <thead>
                        <tr>
                            <th>Roomboy</th>
                            <th>On duty</th>
                            <th>Off duty</th>
                            <th class="text-right">Time</th>
                            <th>How it ended</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr v-for="(d, i) in report.duty" :key="i">
                            <td><PersonPill :name="d.name" /></td>
                            <td>{{ time(d.started_at) }}</td>
                            <td>{{ time(d.ended_at) }}</td>
                            <td class="r tabular">{{ hours(d.minutes) }}</td>
                            <td><StatusLabel :tone="d.ended ? 'neutral' : 'ok'" :label="d.ended ?? 'On duty now'" /></td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>
    </BackOfficeLayout>
</template>
