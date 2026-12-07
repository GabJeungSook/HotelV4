<!-- New screen: Kiosk history (no mockup frame; built on the Guest movements report) -->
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
import { formatDateTime } from '@/Composables/useDateTime';
import { formatMoney } from '@/Composables/useMoney';
import { useReport } from '@/Composables/useReport';
import BackOfficeLayout from '@/Layouts/BackOfficeLayout.vue';

/**
 * Kiosk history (admin and supervisor): every room picked at the lobby kiosk over a day, week,
 * month or overall, newest first, with what became of it (still held, checked in at the desk,
 * checked out, expired because the guest never came back, or released by the desk), and the
 * checkouts guests asked for at the kiosk. Filterable by outcome. Read from stays only.
 */
type Range = 'day' | 'week' | 'month' | 'overall';
type Outcome = 'all' | 'held' | 'checked_in' | 'checked_out' | 'expired' | 'released';

const props = defineProps<{
    report: {
        date: string;
        range: Range;
        from: string;
        to: string;
        outcome: Outcome;
        total: number;
        came_back: number;
        came_back_pct: number | null;
        counts: Record<Exclude<Outcome, 'all'>, number>;
        rows: {
            id: number;
            held_at: string | null;
            code: string;
            guest: string;
            room: string;
            room_type: string;
            option: string;
            amount: number;
            outcome: Exclude<Outcome, 'all'>;
            came_back_at: string | null;
            wait_minutes: number | null;
            checked_in_by: string;
            checked_out_at: string | null;
            ended_at: string | null;
        }[];
        checkouts: { id: number; requested_at: string | null; code: string; guest: string; room: string; checked_out_at: string | null; checked_out_by: string }[];
    };
}>();

const r = useReport();
const date = ref(props.report.date);
const range = ref<Range>(props.report.range);
const outcome = ref<Outcome>(props.report.outcome);
watch([date, range, outcome], ([d, rg, o]) => r.go('reports.kiosk', {}, { date: rg === 'overall' ? null : d, range: rg === 'day' ? null : rg, outcome: o === 'all' ? null : o }));

const oneDay = computed(() => props.report.from === props.report.to);
const heading = computed(() => {
    if (props.report.range === 'overall') {
        return `Overall since ${formatDateTime(`${props.report.from}T12:00:00+08:00`, 'date')}`;
    }

    return oneDay.value ? formatDateTime(`${props.report.from}T12:00:00+08:00`, 'businessDate').replace(',', '') : `${props.report.from} to ${props.report.to}`;
});

const label: Record<Exclude<Outcome, 'all'>, string> = { held: 'Still held', checked_in: 'Checked in', checked_out: 'Checked out', expired: 'Expired', released: 'Released' };
const tone: Record<Exclude<Outcome, 'all'>, 'ok' | 'info' | 'warn' | 'bad' | 'neutral'> = { held: 'warn', checked_in: 'ok', checked_out: 'info', expired: 'bad', released: 'neutral' };
const when = (iso: string | null): string => (iso === null ? '—' : formatDateTime(iso, oneDay.value ? 'time' : 'dayTime'));

const cards = computed(() => [
    { key: 'total', label: 'Held at the kiosk', value: String(props.report.total), sub: null as string | null },
    { key: 'came', label: 'Came to the desk', value: String(props.report.came_back), sub: props.report.came_back_pct === null ? null : `${props.report.came_back_pct}% of holds` },
    { key: 'out', label: 'Checked out', value: String(props.report.counts.checked_out), sub: null },
    { key: 'expired', label: 'Expired, never came', value: String(props.report.counts.expired), sub: null },
    { key: 'released', label: 'Released by the desk', value: String(props.report.counts.released), sub: null },
    { key: 'held', label: 'Still held', value: String(props.report.counts.held), sub: null },
]);
</script>

<template>
    <BackOfficeLayout current="kiosk-history" :title="`Kiosk history · ${heading}`">
        <Head title="Kiosk history" />
        <PageHeader>
            <ExportMenu csv :print="false" @csv="r.download(route('reports.kiosk', { date: report.date, range: report.range, outcome: report.outcome, export: 'csv' }))" />
        </PageHeader>

        <div class="no-print mb-4 flex flex-wrap items-center gap-3">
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
            <PeriodSegments
                v-model="outcome"
                label="Outcome"
                :items="[
                    { value: 'all', label: 'All' },
                    { value: 'held', label: 'Still held' },
                    { value: 'checked_in', label: 'Checked in' },
                    { value: 'checked_out', label: 'Checked out' },
                    { value: 'expired', label: 'Expired' },
                    { value: 'released', label: 'Released' },
                ]"
            />
        </div>

        <div class="mb-4 grid grid-cols-3 gap-3 max-[900px]:grid-cols-2 lg:grid-cols-6" data-test="kiosk-counts">
            <div v-for="c in cards" :key="c.key" class="rounded-card border border-default bg-default px-4 py-3">
                <p class="text-xs text-muted">{{ c.label }}</p>
                <p class="mt-0.5 text-xl font-semibold text-highlighted tabular">{{ c.value }}</p>
                <p v-if="c.sub" class="text-xs text-muted">{{ c.sub }}</p>
            </div>
        </div>

        <div class="print-a4 mb-4 overflow-x-auto rounded-card border border-default bg-default p-4">
            <h2 class="mb-3 text-sm font-semibold text-highlighted">Rooms held at the kiosk</h2>
            <EmptyState v-if="report.rows.length === 0" title="No kiosk holds" text="No room was picked at the kiosk that matches these filters." />
            <table v-else class="dtable" data-test="kiosk-holds">
                <thead>
                    <tr>
                        <th>Held</th>
                        <th>Guest</th>
                        <th>Room</th>
                        <th>Stay</th>
                        <th>Outcome</th>
                        <th>Came to desk</th>
                        <th>Checked out</th>
                        <th class="text-right">Amount</th>
                    </tr>
                </thead>
                <tbody>
                    <tr v-for="row in report.rows" :key="row.id">
                        <td class="whitespace-nowrap">{{ when(row.held_at) }}</td>
                        <td class="whitespace-nowrap">{{ row.guest }} <span class="text-muted">· {{ row.code }}</span></td>
                        <td class="whitespace-nowrap tabular">{{ row.room || '—' }}<span v-if="row.room_type" class="text-muted"> · {{ row.room_type }}</span></td>
                        <td class="whitespace-nowrap">{{ row.option }}</td>
                        <td class="whitespace-nowrap">
                            <StatusLabel :tone="tone[row.outcome]" :label="label[row.outcome]" />
                            <span v-if="row.ended_at" class="ml-1 text-xs text-muted">{{ when(row.ended_at) }}</span>
                        </td>
                        <td class="whitespace-nowrap">
                            <template v-if="row.came_back_at">
                                {{ when(row.came_back_at) }}
                                <span v-if="row.wait_minutes !== null" class="text-xs text-muted">· {{ row.wait_minutes }} min later</span>
                                <PersonPill v-if="row.checked_in_by" :name="row.checked_in_by" class="ml-1" />
                            </template>
                            <span v-else class="text-muted">—</span>
                        </td>
                        <td class="whitespace-nowrap">{{ when(row.checked_out_at) }}</td>
                        <td class="text-right num">{{ formatMoney(row.amount) }}</td>
                    </tr>
                </tbody>
            </table>
        </div>

        <div v-if="report.checkouts.length > 0" class="print-a4 overflow-x-auto rounded-card border border-default bg-default p-4">
            <h2 class="mb-3 text-sm font-semibold text-highlighted">Checkouts asked for at the kiosk</h2>
            <table class="dtable" data-test="kiosk-checkouts">
                <thead>
                    <tr>
                        <th>Asked</th>
                        <th>Guest</th>
                        <th>Room</th>
                        <th>Checked out</th>
                        <th>By</th>
                    </tr>
                </thead>
                <tbody>
                    <tr v-for="c in report.checkouts" :key="c.id">
                        <td class="whitespace-nowrap">{{ when(c.requested_at) }}</td>
                        <td class="whitespace-nowrap">{{ c.guest }} <span class="text-muted">· {{ c.code }}</span></td>
                        <td class="tabular">{{ c.room || '—' }}</td>
                        <td class="whitespace-nowrap">
                            <template v-if="c.checked_out_at">{{ when(c.checked_out_at) }}</template>
                            <StatusLabel v-else tone="warn" label="Waiting at the desk" />
                        </td>
                        <td><PersonPill v-if="c.checked_out_by" :name="c.checked_out_by" /><span v-else class="text-muted">—</span></td>
                    </tr>
                </tbody>
            </table>
        </div>
    </BackOfficeLayout>
</template>
