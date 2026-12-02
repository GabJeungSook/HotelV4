<!-- No mockup frame: "Shift so far", added for Gab 2026-12-02 in the style of Shift cash (21). -->
<script setup lang="ts">
import { Link } from "@inertiajs/vue3";
import { computed } from "vue";
import StatusLabel from "@/Components/StatusLabel.vue";
import { formatDateTime } from "@/Composables/useDateTime";
import { formatMoney } from "@/Composables/useMoney";
import { usePolling } from "@/Composables/usePolling";
import FrontDeskLayout from "@/Layouts/FrontDeskLayout.vue";

/**
 * What a supervisor may ask the desk mid-shift: how many guests are in, how many checked in and
 * out, extended, transferred or cancelled, and what each guest availed. No cash figures: the
 * count stays blind. Sales by kind appear only where the admin turned on "Front desk sees
 * sales", and they are what was charged, never what is in the drawer.
 */
interface Availed {
    item: string;
    kind: string;
    count: number;
    amount: number | null;
}
interface Guest {
    id: number;
    code: string;
    room: string | null;
    guest: string;
    state: "checked_in" | "checked_out" | "cancelled";
    checked_in_at: string | null;
    checked_out_at: string | null;
    availed: Availed[];
    charged: number | null;
}

const props = defineProps<{
    period: string;
    opened_at: string;
    counts: {
        in_house: number;
        checked_in: number;
        checked_out: number;
        extended: number;
        extensions: number;
        transferred: number;
        cancelled: number;
    };
    guests: Guest[];
    shows_sales: boolean;
    sales?: Record<string, number>;
}>();

usePolling(["counts", "guests", "sales"], 30);

const tiles = computed(() => [
    { label: "In house now", value: props.counts.in_house },
    { label: "Checked in", value: props.counts.checked_in },
    { label: "Checked out", value: props.counts.checked_out },
    {
        label: "Extended",
        value: props.counts.extended,
        note:
            props.counts.extensions !== props.counts.extended
                ? `${props.counts.extensions} extensions`
                : undefined,
    },
    { label: "Transferred", value: props.counts.transferred },
    { label: "Cancelled", value: props.counts.cancelled },
]);

const SALES_LABELS: [string, string][] = [
    ["room", "Rooms"],
    ["extension", "Extensions"],
    ["transfer_difference", "Transfer differences"],
    ["food_drink", "Food & drinks"],
    ["amenity", "Amenities"],
    ["damage", "Damages"],
    ["event_hall", "Event hall"],
    ["forfeited_deposit", "Forfeited deposits"],
    ["discount", "Discounts"],
];
const salesRows = computed(() =>
    SALES_LABELS.map(([key, label]) => ({
        label,
        amount: props.sales?.[key] ?? 0,
    })).filter((r) => r.amount !== 0),
);

function status(g: Guest): { label: string; tone: "ok" | "neutral" | "bad" } {
    if (g.state === "checked_in") {
        return { label: "In house", tone: "ok" };
    }

    return g.state === "cancelled"
        ? { label: "Cancelled", tone: "bad" }
        : {
              label: `Out ${formatDateTime(g.checked_out_at, "time")}`,
              tone: "neutral",
          };
}
</script>

<template>
    <FrontDeskLayout current="shift-so-far" :title="`${period} shift so far`">
        <p class="mb-4 text-sm text-muted">
            Since {{ formatDateTime(opened_at, "time") }}. Refreshes every 30
            seconds.
        </p>

        <section
            class="grid grid-cols-2 gap-px overflow-hidden rounded-card border border-default bg-(--hm-line) sm:grid-cols-3 xl:grid-cols-6"
            aria-label="This shift in numbers"
            data-counts
        >
            <div
                v-for="t in tiles"
                :key="t.label"
                class="bg-default px-4 py-3.5"
            >
                <p class="text-[12.5px] text-muted">{{ t.label }}</p>
                <p
                    class="mt-0.5 text-[26px] leading-8 font-semibold text-highlighted tabular"
                >
                    {{ t.value }}
                </p>
                <p v-if="t.note" class="text-[12px] text-muted">{{ t.note }}</p>
            </div>
        </section>

        <section
            v-if="shows_sales"
            class="mt-5 rounded-card border border-default bg-default p-4"
            data-sales
        >
            <div class="flex flex-wrap items-baseline justify-between gap-2">
                <h2 class="text-sm font-semibold text-highlighted">
                    Sales charged this shift
                </h2>
                <p class="text-[12px] text-muted">
                    What was charged, not the cash in the drawer.
                </p>
            </div>
            <dl
                class="mt-3 grid gap-x-8 gap-y-1.5 text-[13.5px] sm:grid-cols-2 lg:grid-cols-3"
            >
                <div
                    v-for="r in salesRows"
                    :key="r.label"
                    class="flex justify-between gap-4"
                >
                    <dt class="text-muted">{{ r.label }}</dt>
                    <dd class="tabular">{{ formatMoney(r.amount) }}</dd>
                </div>
            </dl>
            <p
                class="mt-3 flex justify-between border-t border-default pt-2.5 text-[15px] font-semibold text-highlighted"
            >
                <span>Total</span
                ><span class="tabular">{{
                    formatMoney(sales?.total ?? 0)
                }}</span>
            </p>
        </section>

        <section
            class="mt-5 overflow-hidden rounded-card border border-default bg-default"
        >
            <h2
                class="border-b border-default px-4 py-3 text-sm font-semibold text-highlighted"
            >
                Guests this shift · {{ guests.length }}
            </h2>
            <p
                v-if="guests.length === 0"
                class="px-4 py-10 text-center text-sm text-muted"
            >
                No guests yet this shift.
            </p>
            <table v-else class="w-full text-left text-[13.5px]" data-guests>
                <thead class="text-[12px] text-muted">
                    <tr class="border-b border-default">
                        <th class="px-4 py-2 font-medium">Room</th>
                        <th class="px-4 py-2 font-medium">Guest</th>
                        <th class="px-4 py-2 font-medium">Status</th>
                        <th class="px-4 py-2 font-medium">What they availed</th>
                        <th
                            v-if="shows_sales"
                            class="px-4 py-2 text-right font-medium"
                        >
                            Charged
                        </th>
                    </tr>
                </thead>
                <tbody class="divide-y divide-default">
                    <tr v-for="g in guests" :key="g.id" class="align-top">
                        <td
                            class="px-4 py-3 font-semibold text-highlighted tabular"
                        >
                            {{ g.room ?? "—" }}
                        </td>
                        <td class="px-4 py-3">
                            <Link
                                :href="route('stays.show', g.id)"
                                class="hm-focus rounded font-medium text-highlighted hover:text-primary"
                                >{{ g.guest }}</Link
                            >
                            <p class="text-[12px] text-muted">
                                {{ g.code }} · in
                                {{ formatDateTime(g.checked_in_at, "time") }}
                            </p>
                        </td>
                        <td class="px-4 py-3">
                            <StatusLabel
                                :tone="status(g).tone"
                                :label="status(g).label"
                            />
                        </td>
                        <td class="px-4 py-3">
                            <ul class="space-y-0.5">
                                <li
                                    v-for="a in g.availed"
                                    :key="a.item"
                                    class="flex justify-between gap-4"
                                >
                                    <span
                                        >{{ a.item
                                        }}<span
                                            v-if="a.count > 1"
                                            class="text-muted"
                                        >
                                            × {{ a.count }}</span
                                        ></span
                                    >
                                    <span
                                        v-if="shows_sales"
                                        class="text-muted tabular"
                                        >{{ formatMoney(a.amount ?? 0) }}</span
                                    >
                                </li>
                                <li
                                    v-if="g.availed.length === 0"
                                    class="text-muted"
                                >
                                    Nothing standing (all reversed)
                                </li>
                            </ul>
                        </td>
                        <td
                            v-if="shows_sales"
                            class="px-4 py-3 text-right font-semibold tabular"
                        >
                            {{ formatMoney(g.charged ?? 0) }}
                        </td>
                    </tr>
                </tbody>
            </table>
        </section>
    </FrontDeskLayout>
</template>
