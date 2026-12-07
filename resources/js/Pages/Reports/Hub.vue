<!-- Mockup 36 -->
<script setup lang="ts">
import { Head, Link } from '@inertiajs/vue3';
import { computed } from 'vue';
import CheckResult, { type Difference } from '@/Components/CheckResult.vue';
import { formatDateTime } from '@/Composables/useDateTime';
import { useShared } from '@/Composables/useShared';
import BackOfficeLayout from '@/Layouts/BackOfficeLayout.vue';

/**
 * Report hub (36): one card per report, and the result of the check of the previous business
 * date (the same check as the nightly ReconcileBusinessDay job: shift totals, daily totals and
 * drawer cash recomputed from the ledger).
 */
const props = defineProps<{
    branch: { id: number; name: string };
    check: { date: string; checked: boolean; differences: Difference[] };
    /** The shift "Z-report" opens: the last closed one, else the open shift as a preview, else none (the list). */
    latest_shift_id: number | null;
    latest_is_preview: boolean;
    today: string;
}>();

const { props: shared } = useShared();
const seesKiosk = computed(() => ['admin', 'supervisor'].includes(shared.value.auth?.role ?? ''));

const cards = computed(() => [
    { title: 'Shift reports', text: 'Cash, sales and over/short for each shift', href: route('reports.shifts'), icon: 'i-solar-banknote-2-bold-duotone', tile: 'bg-primary-50 text-primary' },
    { title: 'Daily sales', text: 'Sales by category, by day, week or month', href: route('reports.daily'), icon: 'i-solar-chart-2-bold-duotone', tile: 'bg-info-50 text-info' },
    { title: 'Z-report', text: props.latest_is_preview ? 'No shift closed yet. Opens a preview of the open shift' : 'Per-room chart and floor totals for one shift', href: props.latest_shift_id ? route('reports.z', props.latest_shift_id) : route('reports.shifts'), icon: 'i-solar-list-bold-duotone', tile: 'bg-violet-50 text-violet' },
    { title: 'Occupancy & guests', text: 'Check-ins, check-outs, extensions, transfers', href: route('reports.occupancy'), icon: 'i-solar-bed-bold-duotone', tile: 'bg-ok-50 text-ok' },
    { title: 'Guest movements', text: 'A log of arrivals, departures, extensions, transfers + guest mix', href: route('reports.guests'), icon: 'i-solar-users-group-rounded-bold-duotone', tile: 'bg-teal-50 text-teal' },
    { title: 'Housekeeping', text: 'Cleans, time taken, late rooms', href: route('reports.housekeeping'), icon: 'i-solar-broom-bold-duotone', tile: 'bg-clay-50 text-clay' },
    { title: 'Inventory', text: 'Stock in, sold, wastage, on hand', href: route('reports.inventory'), icon: 'i-solar-box-bold-duotone', tile: 'bg-warn-50 text-warn' },
    { title: 'Expenses', text: 'Cash expenses by category, over any range', href: route('reports.expenses'), icon: 'i-solar-bill-list-bold-duotone', tile: 'bg-clay-50 text-clay' },
    { title: 'Audit trail', text: 'Voids, cancels, transfers, approvals', href: route('reports.audit'), icon: 'i-solar-lock-bold-duotone', tile: 'bg-grey-50 text-muted' },
    { title: 'Approvals & overrides', text: 'Who approved what, when and why, over any range', href: route('reports.approvals'), icon: 'i-solar-shield-check-bold-duotone', tile: 'bg-violet-50 text-violet' },
    ...(seesKiosk.value
        ? [{ title: 'Kiosk history', text: 'Rooms held at the kiosk and what became of them', href: route('reports.kiosk'), icon: 'i-solar-monitor-bold-duotone', tile: 'bg-info-50 text-info' }]
        : []),
]);

const day = computed(() => formatDateTime(`${props.check.date}T12:00:00+08:00`, 'date').replace(/ \d{4}$/, ''));
</script>

<template>
    <BackOfficeLayout current="reports" :title="`Reports · ${branch.name.replace(/^Hotel /, '')}`">
        <Head title="Reports" />
        <!-- Last night's check first: it says whether the figures below can be trusted (Gab, 2026-12-02). -->
        <div class="mb-4 empty:hidden [&>*:first-child]:mt-0">
            <CheckResult
                :checked="check.checked"
                :differences="check.differences"
                :pass-text="`Last night's check passed: shift totals, daily totals and drawer cash all agree for ${day}.`"
                :idle-text="`No closed shift on ${day} to check.`"
            />
        </div>
        <div class="grid grid-cols-3 gap-4 max-[900px]:grid-cols-2 max-[560px]:grid-cols-1">
            <Link
                v-for="card in cards"
                :key="card.title"
                :href="card.href"
                class="hm-focus group flex items-center gap-3.5 rounded-card border border-default bg-default px-[18px] py-4 transition-colors duration-120 ease-out hover:bg-elevated"
            >
                <span class="flex size-10 shrink-0 items-center justify-center rounded-control" :class="card.tile">
                    <UIcon :name="card.icon" class="size-6" />
                </span>
                <div class="min-w-0 flex-1">
                    <b class="text-highlighted">{{ card.title }}</b>
                    <p class="mt-0.5 text-[13px] text-muted">{{ card.text }}</p>
                </div>
                <UIcon name="i-solar-alt-arrow-right-linear" class="size-4 shrink-0 text-dimmed transition-transform duration-120 group-hover:translate-x-0.5" />
            </Link>
        </div>

    </BackOfficeLayout>
</template>
