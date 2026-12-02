<script setup lang="ts">
import { Link } from '@inertiajs/vue3';
import { computed } from 'vue';
import StatusLabel from '@/Components/StatusLabel.vue';
import { formatDateTime } from '@/Composables/useDateTime';
import { formatMoney } from '@/Composables/useMoney';

/**
 * What a dashboard KPI card is made of (Gab, 2026-12-02), in a side sheet: sales by kind, room
 * type, stay option, product, payment method and front desk; rooms by status, floor and type with
 * who is in house; or the guests who arrived and left in the period. Built from what
 * DashboardService::breakdown sends; no figures are worked out here.
 */
interface Line {
    label: string;
    quantity: number;
    amount: number;
}
interface Person {
    stay_id: number;
    room: string;
    guest: string;
    state?: string;
    shift?: string;
    type?: string;
    at?: string | null;
    out?: string | null;
}
export interface Breakdown {
    card: 'sales' | 'occupancy' | 'inout';
    blind?: boolean;
    period?: string;
    totals?: { gross: number; discount: number; net: number; rooms: number; extras: number; collected: number; refunds: number };
    room_types?: Line[];
    stay_options?: Line[];
    products?: Line[];
    discounts?: Line[];
    methods?: { method: string; count: number; amount: number; refunds: number }[];
    staff?: { name: string; count: number; amount: number }[];
    rooms?: { total: number; occupied: number; vacant: number; to_clean: number; cleaning: number; held: number; blocked: number };
    floors?: { label: string; total: number; occupied: number }[];
    types?: { label: string; total: number; occupied: number }[];
    in_house?: Person[];
    checkins?: number;
    checkouts?: number;
    arrivals?: Person[];
    departures?: Person[];
}

const props = defineProps<{ data: Breakdown | null; loading: boolean }>();

const METHOD: Record<string, string> = { cash: 'Cash', gcash: 'GCash', card: 'Card', deposit: 'From deposit' };
const pct = (part: number, whole: number) => (whole > 0 ? Math.round((part * 100) / whole) : 0);

const roomStatuses = computed(() => {
    const r = props.data?.rooms;
    if (!r) {
        return [];
    }

    return [
        { label: 'Occupied', n: r.occupied, tone: 'info' as const },
        { label: 'Vacant', n: r.vacant, tone: 'ok' as const },
        { label: 'Held at the kiosk', n: r.held, tone: 'primary' as const },
        { label: 'To clean', n: r.to_clean, tone: 'clay' as const },
        { label: 'Cleaning', n: r.cleaning, tone: 'violet' as const },
        { label: 'Blocked', n: r.blocked, tone: 'neutral' as const },
    ].filter((s) => s.n > 0);
});

function stateTone(state?: string): { label: string; tone: 'ok' | 'neutral' | 'bad' } {
    if (state === 'checked_in') {
        return { label: 'In house', tone: 'ok' };
    }

    return state === 'cancelled' ? { label: 'Cancelled', tone: 'bad' } : { label: 'Checked out', tone: 'neutral' };
}
</script>

<template>
    <div class="space-y-6 text-[13.5px]" data-breakdown>
        <template v-if="loading || !data">
            <USkeleton v-for="i in 4" :key="i" class="h-16 w-full" />
        </template>

        <!-- Sales -->
        <template v-else-if="data.card === 'sales' && data.blind">
            <p class="text-muted">The sales show after your shift closes.</p>
        </template>
        <template v-else-if="data.card === 'sales' && data.totals">
            <section>
                <dl class="space-y-1.5">
                    <div class="flex justify-between"><dt class="text-muted">Gross sales</dt><dd class="tabular">{{ formatMoney(data.totals.gross) }}</dd></div>
                    <div v-if="data.totals.discount" class="flex justify-between"><dt class="text-muted">Discounts</dt><dd class="tabular">−{{ formatMoney(data.totals.discount) }}</dd></div>
                    <div class="flex justify-between border-t border-default pt-1.5 font-semibold text-highlighted"><dt>Net sales</dt><dd class="tabular">{{ formatMoney(data.totals.net) }}</dd></div>
                    <div class="flex justify-between"><dt class="text-muted">Rooms</dt><dd class="tabular">{{ formatMoney(data.totals.rooms) }}</dd></div>
                    <div class="flex justify-between"><dt class="text-muted">Extras</dt><dd class="tabular">{{ formatMoney(data.totals.extras) }}</dd></div>
                </dl>
            </section>

            <section v-for="group in [
                { title: 'By room type', rows: data.room_types ?? [] },
                { title: 'By stay', rows: data.stay_options ?? [] },
                { title: 'Top extras', rows: data.products ?? [] },
                { title: 'Discounts given', rows: data.discounts ?? [] },
            ].filter((g) => g.rows.length)" :key="group.title">
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">{{ group.title }}</h3>
                <ul class="divide-y divide-default rounded-lg border border-default">
                    <li v-for="r in group.rows" :key="r.label" class="flex items-center justify-between gap-3 px-3 py-2">
                        <span>{{ r.label }}<span v-if="r.quantity" class="text-muted"> × {{ r.quantity }}</span></span>
                        <span class="tabular">{{ formatMoney(r.amount) }}</span>
                    </li>
                </ul>
            </section>

            <section v-if="data.methods?.length">
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">How guests paid</h3>
                <ul class="space-y-2.5">
                    <li v-for="m in data.methods" :key="m.method">
                        <div class="flex justify-between">
                            <span>{{ METHOD[m.method] ?? m.method }} <span class="text-muted">· {{ m.count }} {{ m.count === 1 ? 'payment' : 'payments' }}</span></span>
                            <span class="tabular">{{ formatMoney(m.amount - m.refunds) }}</span>
                        </div>
                        <p v-if="m.refunds" class="text-[12px] text-muted">{{ formatMoney(m.amount) }} taken, {{ formatMoney(m.refunds) }} handed back</p>
                    </li>
                </ul>
            </section>

            <section v-if="data.staff?.length">
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">Collected by</h3>
                <ul class="divide-y divide-default rounded-lg border border-default">
                    <li v-for="s in data.staff" :key="s.name" class="flex justify-between gap-3 px-3 py-2">
                        <span>{{ s.name }} <span class="text-muted">· {{ s.count }}</span></span>
                        <span class="tabular">{{ formatMoney(s.amount) }}</span>
                    </li>
                </ul>
            </section>
        </template>

        <!-- Occupancy -->
        <template v-else-if="data.card === 'occupancy' && data.rooms">
            <section>
                <p class="text-muted">{{ data.rooms.occupied }} of {{ data.rooms.total }} rooms occupied right now.</p>
                <ul class="mt-3 grid grid-cols-2 gap-2">
                    <li v-for="s in roomStatuses" :key="s.label" class="flex items-center justify-between rounded-lg border border-default px-3 py-2">
                        <StatusLabel :tone="s.tone" :label="s.label" />
                        <b class="text-[15px] text-highlighted tabular">{{ s.n }}</b>
                    </li>
                </ul>
            </section>
            <section v-for="group in [{ title: 'By floor', rows: data.floors ?? [] }, { title: 'By room type', rows: data.types ?? [] }]" :key="group.title">
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">{{ group.title }}</h3>
                <ul class="space-y-2">
                    <li v-for="r in group.rows" :key="r.label">
                        <div class="flex justify-between"><span>{{ r.label }}</span><span class="text-muted tabular">{{ r.occupied }} of {{ r.total }}</span></div>
                        <div class="mt-1 h-1.5 overflow-hidden rounded-full bg-elevated"><div class="h-full rounded-full bg-primary" :style="{ width: `${pct(r.occupied, r.total)}%` }" /></div>
                    </li>
                </ul>
            </section>
            <section>
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">In house · {{ data.in_house?.length ?? 0 }}</h3>
                <p v-if="!data.in_house?.length" class="text-muted">Nobody is checked in right now.</p>
                <ul v-else class="divide-y divide-default rounded-lg border border-default">
                    <li v-for="g in data.in_house" :key="g.stay_id" class="flex items-center justify-between gap-3 px-3 py-2">
                        <span><b class="tabular text-highlighted">{{ g.room }}</b> · <Link :href="route('stays.show', g.stay_id)" class="hm-focus rounded hover:text-primary">{{ g.guest }}</Link> <span class="text-muted">· {{ g.type }}</span></span>
                        <span class="shrink-0 text-muted">out {{ formatDateTime(g.out, 'time') }}</span>
                    </li>
                </ul>
            </section>
        </template>

        <!-- In · out -->
        <template v-else-if="data.card === 'inout'">
            <p class="text-muted">{{ data.checkins }} checked in and {{ data.checkouts }} checked out {{ data.period }}.</p>
            <section v-for="group in [{ title: 'Checked in', rows: data.arrivals ?? [] }, { title: 'Checked out', rows: data.departures ?? [] }]" :key="group.title">
                <h3 class="mb-2 text-[13px] font-semibold text-highlighted">{{ group.title }} · {{ group.rows.length }}</h3>
                <p v-if="!group.rows.length" class="text-muted">None {{ data.period }}.</p>
                <ul v-else class="divide-y divide-default rounded-lg border border-default">
                    <li v-for="g in group.rows" :key="`${group.title}-${g.stay_id}`" class="flex items-center justify-between gap-3 px-3 py-2">
                        <span class="min-w-0"><b class="tabular text-highlighted">{{ g.room }}</b> · {{ g.guest }}</span>
                        <span class="flex shrink-0 items-center gap-2">
                            <StatusLabel v-if="group.title === 'Checked in'" :tone="stateTone(g.state).tone" :label="stateTone(g.state).label" />
                            <span class="text-muted tabular">{{ g.shift }} · {{ formatDateTime(g.at, 'auto') }}</span>
                        </span>
                    </li>
                </ul>
            </section>
        </template>
    </div>
</template>
