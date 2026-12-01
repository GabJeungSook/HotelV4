<script setup lang="ts">
import { computed } from 'vue';
import TotalRow from '@/Components/TotalRow.vue';
import { formatDateTime } from '@/Composables/useDateTime';
import { formatMoney } from '@/Composables/useMoney';

/**
 * The ledger rows behind a report figure (37, 37b, 38: "every figure can be clicked to list the
 * ledger lines behind it"). A side sheet (DESIGN_SYSTEM USlideover); the rows come from the
 * server and add up to the figure, which the footer shows.
 */
export interface LedgerRow {
    id: number;
    at: string;
    code: string | null;
    room: string | null;
    description: string;
    by: string;
    amount: number;
}

export interface Ledger {
    title: string;
    rows: LedgerRow[];
    /** Of every row behind the figure, not just this page. */
    total: number;
    count?: number;
    page?: number;
    per_page?: number;
}

const props = defineProps<{ ledger: Ledger | null; label?: string; loading?: boolean }>();
const emit = defineEmits<{ page: [page: number] }>();
const open = defineModel<boolean>('open', { default: false });

// A long list comes a page at a time; the total is always of every row (Gab, 2026-12-01).
const count = computed(() => props.ledger?.count ?? props.ledger?.rows.length ?? 0);
const page = computed(() => props.ledger?.page ?? 1);
const perPage = computed(() => props.ledger?.per_page ?? count.value);
const pages = computed(() => (perPage.value > 0 ? Math.max(1, Math.ceil(count.value / perPage.value)) : 1));
const range = computed(() => {
    const first = (page.value - 1) * perPage.value + 1;

    return `Showing ${first.toLocaleString()}–${(first + (props.ledger?.rows.length ?? 0) - 1).toLocaleString()} of ${count.value.toLocaleString()}`;
});
</script>

<template>
    <USlideover v-model:open="open" side="right" :overlay="false" :title="label ?? ledger?.title ?? 'Ledger rows'" :ui="{ content: 'max-w-[420px]' }">
        <template #body>
            <div v-if="loading" class="flex flex-col gap-2">
                <USkeleton v-for="n in 5" :key="n" class="h-10 w-full" />
            </div>
            <p v-else-if="!ledger || ledger.rows.length === 0" class="text-sm text-muted">No ledger rows are behind this figure.</p>
            <table v-else class="dtable">
                <tbody>
                    <tr v-for="row in ledger.rows" :key="row.id">
                        <td class="!whitespace-normal">
                            <p class="text-highlighted">{{ row.description }}</p>
                            <p class="text-xs text-muted">
                                {{ formatDateTime(row.at, 'auto') }}<template v-if="row.code"> · {{ row.code }}</template
                                ><template v-if="row.room"> · Room {{ row.room }}</template> · {{ row.by }}
                            </p>
                        </td>
                        <td class="r">{{ formatMoney(row.amount, 'column') }}</td>
                    </tr>
                </tbody>
            </table>
        </template>
        <template v-if="ledger && ledger.rows.length" #footer>
            <div class="flex w-full flex-col gap-2">
                <div v-if="pages > 1" class="flex items-center justify-between gap-2 text-xs text-muted" data-test="ledger-pages">
                    <span>{{ range }}</span>
                    <span class="flex gap-1">
                        <UButton size="xs" color="neutral" variant="outline" icon="i-solar-alt-arrow-left-linear" label="Earlier" :disabled="page <= 1 || loading" @click="emit('page', page - 1)" />
                        <UButton size="xs" color="neutral" variant="outline" trailing-icon="i-solar-alt-arrow-right-linear" label="Later" :disabled="page >= pages || loading" @click="emit('page', page + 1)" />
                    </span>
                </div>
                <TotalRow class="w-full" :label="`${count.toLocaleString()} ${count === 1 ? 'row' : 'rows'}`" :amount="ledger.total" />
            </div>
        </template>
    </USlideover>
</template>
