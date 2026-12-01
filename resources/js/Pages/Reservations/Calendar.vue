<!-- Mockup 57 (Calendar tab) -->
<script setup lang="ts">
import { router } from '@inertiajs/vue3';
import { computed } from 'vue';
import PageHeader from '@/Components/PageHeader.vue';
import FrontDeskLayout from '@/Layouts/FrontDeskLayout.vue';

/**
 * Reservations · Calendar (57): a month of free rooms per type, Monday first. Each day shows how
 * many rooms of each type are free for that day — the same count and the same rule the save
 * check uses, so a number here is a room ReserveRoom will accept. A type's line opens a new
 * reservation (58) for that day and type; the date opens that day's reservations. Past days
 * carry no number.
 */
interface Day {
    date: string;
    day: number;
    in_month: boolean;
    today: boolean;
    past: boolean;
    free: Record<number, number> | null;
}

const props = defineProps<{
    month: string;
    label: string;
    prev: string;
    next: string;
    can_go_back: boolean;
    types: { id: number; name: string; of: number }[];
    days: Day[];
    today: string;
}>();

const tabs = [
    { value: 'today', label: 'Today' },
    { value: 'upcoming', label: 'Upcoming' },
    { value: 'past', label: 'Past' },
    { value: 'calendar', label: 'Calendar' },
];
const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weeks = computed(() => Array.from({ length: Math.ceil(props.days.length / 7) }, (_, i) => props.days.slice(i * 7, i * 7 + 7)));

function goTab(tab: string): void {
    if (tab !== 'calendar') {
        router.get(route('reservations.index'), { tab });
    }
}

function goMonth(month: string): void {
    router.get(route('reservations.calendar'), { month }, { preserveScroll: true });
}

function reserve(day: Day, typeId: number): void {
    router.visit(route('reservations.create', { arrival_date: day.date, room_type_id: typeId }));
}

function openDay(day: Day): void {
    // `from` + `month` give the list a "Back to calendar" that returns to this month.
    const back = { from: 'calendar', month: props.month };
    router.get(route('reservations.index'), day.date === props.today ? { tab: 'today', ...back } : { tab: 'upcoming', date: day.date, ...back });
}

/** Colour of a free count: none left in red, a few left (a fifth or fewer) in amber. */
function tone(free: number, of: number): string {
    if (free <= 0) {
        return 'text-bad';
    }

    return free <= Math.max(1, Math.floor(of / 5)) ? 'text-warn' : 'text-ok';
}
</script>

<template>
    <FrontDeskLayout current="reservations" title="Reservations">
        <PageHeader>
            <UButton icon="i-solar-add-square-linear" label="New reservation" @click="router.visit(route('reservations.create'))" />
        </PageHeader>

        <div class="mb-3 flex flex-wrap items-center gap-3">
            <div role="tablist" aria-label="Reservations" class="flex gap-1 rounded-md bg-grey-50 p-1">
                <button
                    v-for="t in tabs"
                    :key="t.value"
                    type="button"
                    role="tab"
                    :aria-selected="t.value === 'calendar'"
                    class="hm-focus cursor-pointer rounded px-3 py-1.5 text-sm"
                    :class="t.value === 'calendar' ? 'bg-default font-medium text-highlighted shadow-xs' : 'text-muted'"
                    @click="goTab(t.value)"
                >
                    {{ t.label }}
                </button>
            </div>
            <span class="flex-1" />
            <div class="flex items-center gap-1">
                <UButton color="neutral" variant="ghost" icon="i-solar-alt-arrow-left-linear" aria-label="Previous month" :disabled="!can_go_back" @click="goMonth(prev)" />
                <span class="min-w-36 text-center text-sm font-semibold text-highlighted" aria-live="polite">{{ label }}</span>
                <UButton color="neutral" variant="ghost" icon="i-solar-alt-arrow-right-linear" aria-label="Next month" @click="goMonth(next)" />
                <UButton color="neutral" variant="outline" size="sm" label="This month" class="ms-1" @click="goMonth(today.slice(0, 7))" />
            </div>
        </div>

        <p class="mb-3 text-[13px] text-muted">
            Free rooms for each day. Pick a room type on a day to reserve it; the date shows that day's reservations.
            <span class="ms-1 inline-flex gap-3">
                <span class="text-ok">● free</span><span class="text-warn">● a few left</span><span class="text-bad">● full</span>
            </span>
        </p>

        <div class="overflow-x-auto rounded-card border border-default bg-default">
            <table class="w-full min-w-[760px] table-fixed border-collapse" :aria-label="`Free rooms, ${label}`">
                <thead>
                    <tr>
                        <th v-for="w in weekdays" :key="w" scope="col" class="border-b border-default px-2 py-2 text-left text-[12px] font-semibold text-muted">{{ w }}</th>
                    </tr>
                </thead>
                <tbody>
                    <tr v-for="(week, wi) in weeks" :key="wi">
                        <td
                            v-for="d in week"
                            :key="d.date"
                            class="h-[118px] border-b border-r border-default p-2 align-top last:border-r-0"
                            :class="[d.in_month ? '' : 'bg-muted/40', d.past ? 'bg-muted/60' : '']"
                            :data-day="d.date"
                        >
                            <button
                                type="button"
                                class="hm-focus mb-1.5 inline-flex size-7 cursor-pointer items-center justify-center rounded-full text-[13px] font-semibold tabular"
                                :class="d.today ? 'bg-primary text-white' : d.in_month && !d.past ? 'text-highlighted hover:bg-grey-50' : 'text-dimmed'"
                                :aria-label="`Reservations on ${d.date}`"
                                @click="openDay(d)"
                            >
                                {{ d.day }}
                            </button>
                            <ul v-if="d.free" class="flex flex-col gap-0.5">
                                <li v-for="t in types" :key="t.id">
                                    <button
                                        type="button"
                                        class="hm-focus flex w-full cursor-pointer items-baseline justify-between gap-2 rounded px-1 py-0.5 text-left text-[12.5px] hover:bg-grey-50"
                                        :aria-label="`${t.name}: ${d.free[t.id] ?? 0} of ${t.of} free on ${d.date}. Reserve.`"
                                        @click="reserve(d, t.id)"
                                    >
                                        <span class="truncate text-muted">{{ t.name }}</span>
                                        <span class="num font-semibold" :class="tone(d.free[t.id] ?? 0, t.of)">
                                            {{ (d.free[t.id] ?? 0) > 0 ? d.free[t.id] : 'Full' }}
                                        </span>
                                    </button>
                                </li>
                            </ul>
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>
    </FrontDeskLayout>
</template>
