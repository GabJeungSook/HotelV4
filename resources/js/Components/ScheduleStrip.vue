<script setup lang="ts">
import { computed } from 'vue';
import { formatDateTime } from '@/Composables/useDateTime';
import { toneBlock } from '@/types/ui';

/**
 * One room's schedule over a window (58, "Rooms for this stay"): its bookings as blocks — in
 * house, a kiosk hold, reserved — with the new stay drawn over them as an outlined block, and
 * any part where they intersect in red, so a clash shows before the reservation is saved.
 * Day boundaries are marked with the day; ticks every 6 hours. Built with CSS only (no chart
 * library, CLAUDE.md). Times are ISO strings; the page shows Manila time.
 */
export interface ScheduleBlock {
    kind: 'in_house' | 'held' | 'reserved';
    from: string;
    to: string;
    guest: string;
}

const props = defineProps<{
    window: [string, string] | string[];
    stay: [string, string] | string[];
    blocks: ScheduleBlock[];
    maintenance?: boolean;
    /** The room number, for the screen reader summary. */
    room: string;
}>();

const start = computed(() => new Date(props.window[0]).getTime());
const end = computed(() => new Date(props.window[1]).getTime());
const span = computed(() => Math.max(1, end.value - start.value));
const pct = (ms: number): number => Math.max(0, Math.min(100, ((ms - start.value) / span.value) * 100));

const labels: Record<ScheduleBlock['kind'], string> = { in_house: 'In house', held: 'Kiosk hold', reserved: 'Reserved' };
const tones: Record<ScheduleBlock['kind'], string> = {
    in_house: toneBlock.primary,
    held: 'border-dashed border-held-line bg-default',
    reserved: toneBlock.info,
};

const placed = computed(() =>
    props.blocks.map((b) => {
        const s = new Date(b.from).getTime();
        const e = new Date(b.to).getTime();

        return { ...b, left: pct(s), width: Math.max(0.8, pct(e) - pct(s)), tone: tones[b.kind], label: labels[b.kind] };
    }),
);

const stayFrom = computed(() => new Date(props.stay[0]).getTime());
const stayTo = computed(() => new Date(props.stay[1]).getTime());

/** Where the new stay intersects an existing booking (or the whole stay, under maintenance). */
const clashes = computed(() => {
    if (props.maintenance) {
        return [{ left: pct(stayFrom.value), width: pct(stayTo.value) - pct(stayFrom.value) }];
    }

    return props.blocks
        .map((b) => [Math.max(stayFrom.value, new Date(b.from).getTime()), Math.min(stayTo.value, new Date(b.to).getTime())] as const)
        .filter(([s, e]) => e > s)
        .map(([s, e]) => ({ left: pct(s), width: Math.max(0.8, pct(e) - pct(s)) }));
});

/** A tick every 6 hours on the hour; midnight ticks carry the day. */
const ticks = computed(() => {
    const out: { left: number; text: string; day: boolean }[] = [];
    const sixHours = 6 * 3600_000;
    // Manila is UTC+8 with no daylight saving: align ticks to Manila midnight, 06:00, 12:00, 18:00.
    const offset = 8 * 3600_000;
    let t = Math.ceil((start.value + offset) / sixHours) * sixHours - offset;

    for (; t < end.value; t += sixHours) {
        const iso = new Date(t).toISOString();
        const midnight = ((t + offset) / 3600_000) % 24 === 0;
        out.push({ left: pct(t), text: midnight ? formatDateTime(iso, 'shiftDate') : formatDateTime(iso, 'time').replace(':00', ''), day: midnight });
    }

    return out;
});

const summary = computed(() => {
    const stay = `New stay ${formatDateTime(props.stay[0], 'dayTime')} to ${formatDateTime(props.stay[1], 'dayTime')}`;
    if (props.maintenance) {
        return `Room ${props.room} is under maintenance. ${stay}.`;
    }
    const others = props.blocks.map((b) => `${labels[b.kind]} ${b.guest} ${formatDateTime(b.from, 'dayTime')} to ${formatDateTime(b.to, 'dayTime')}`).join('; ');

    return `Room ${props.room}: ${others || 'nothing booked'}. ${stay}. ${clashes.value.length ? 'They overlap.' : 'No overlap.'}`;
});
</script>

<template>
    <div class="select-none" role="img" :aria-label="summary">
        <div class="relative h-5 text-[11px] text-muted">
            <span
                v-for="(t, i) in ticks"
                :key="i"
                class="absolute -translate-x-1/2 whitespace-nowrap tabular"
                :class="t.day ? 'font-semibold text-highlighted' : ''"
                :style="{ left: `${t.left}%` }"
            >
                {{ t.text }}
            </span>
        </div>
        <div class="relative h-[52px] overflow-hidden rounded-lg border border-default bg-muted/40">
            <!-- Grid lines: midnight stronger than the 6-hour marks. -->
            <span v-for="(t, i) in ticks" :key="`l${i}`" class="absolute inset-y-0 w-px" :class="t.day ? 'bg-(--ui-border-accented)' : 'bg-(--ui-border)'" :style="{ left: `${t.left}%` }" />

            <div v-if="maintenance" class="absolute inset-0 flex items-center justify-center bg-grey-50 text-[12px] font-medium text-muted">Under maintenance</div>

            <!-- Existing bookings, top lane. -->
            <div
                v-for="(b, i) in placed"
                :key="i"
                class="absolute top-1.5 flex h-[18px] items-center overflow-hidden rounded border px-1.5 text-[11px] leading-none whitespace-nowrap text-highlighted"
                :class="b.tone"
                :style="{ left: `${b.left}%`, width: `${b.width}%` }"
                :title="`${b.label} · ${b.guest} · ${formatDateTime(b.from, 'dayTime')} – ${formatDateTime(b.to, 'dayTime')}`"
            >
                <span class="truncate"><b class="font-semibold">{{ b.label }}</b> · {{ b.guest }}</span>
            </div>

            <!-- The new stay, bottom lane, outlined; clashes in red over both lanes. -->
            <div
                class="absolute bottom-1.5 flex h-[18px] items-center overflow-hidden rounded border-2 border-dashed px-1.5 text-[11px] leading-none font-semibold whitespace-nowrap"
                :class="clashes.length ? 'border-bad text-bad' : 'border-primary text-primary-ink'"
                :style="{ left: `${pct(stayFrom)}%`, width: `${Math.max(0.8, pct(stayTo) - pct(stayFrom))}%` }"
            >
                <span class="truncate">New stay</span>
            </div>
            <div v-for="(c, i) in clashes" :key="`c${i}`" class="pointer-events-none absolute inset-y-0 bg-bad/15 ring-1 ring-bad/50 ring-inset" :style="{ left: `${c.left}%`, width: `${c.width}%` }" />
        </div>
        <div class="mt-2 flex flex-wrap items-center gap-x-4 gap-y-1 text-[11.5px] text-muted">
            <span class="inline-flex items-center gap-1.5"><span class="size-2.5 rounded-sm border" :class="toneBlock.primary" />In house</span>
            <span class="inline-flex items-center gap-1.5"><span class="size-2.5 rounded-sm border border-dashed border-held-line" />Kiosk hold</span>
            <span class="inline-flex items-center gap-1.5"><span class="size-2.5 rounded-sm border" :class="toneBlock.info" />Reserved</span>
            <span class="inline-flex items-center gap-1.5"><span class="size-2.5 rounded-sm border-2 border-dashed border-primary" />New stay</span>
            <span class="inline-flex items-center gap-1.5"><span class="size-2.5 rounded-sm bg-bad/30" />Overlap</span>
        </div>
    </div>
</template>
