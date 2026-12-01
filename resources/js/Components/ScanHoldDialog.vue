<script setup lang="ts">
import { router } from '@inertiajs/vue3';
import { nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { HOLD_CODE } from '@/Composables/useHoldScanner';

/**
 * "Scan QR" on the board (Gab, 2026-12-01): a window that tells the front desk the scanner is
 * ready. The scan itself is read by useHoldScanner on every front desk screen; this window only
 * shows it is working, and takes the code typed by hand when the QR will not scan. The server
 * (BoardController@scan) opens the booking, or comes back here with a toast and the box cleared.
 */
const open = defineModel<boolean>('open', { default: false });

const code = ref('');
const busy = ref(false);
const invalid = ref(false);
const input = ref<{ inputRef?: HTMLInputElement } | null>(null);

function focus(): void {
    nextTick(() => input.value?.inputRef?.focus());
}

function submit(): void {
    const value = code.value.trim().toUpperCase();

    if (!HOLD_CODE.test(value)) {
        invalid.value = true;
        focus();

        return;
    }

    router.get(route('holds.scan'), { code: value }, { preserveState: true, preserveScroll: true });
}

// Show the scan (by the scanner or by hand) going through, then clear the box for the next one.
const offStart = router.on('start', (e) => {
    if (open.value && e.detail.visit.url.pathname.endsWith('/holds/scan')) {
        busy.value = true;
        invalid.value = false;
    }
});
const offFinish = router.on('finish', () => {
    if (busy.value) {
        busy.value = false;
        code.value = '';
        focus();
    }
});
onBeforeUnmount(() => {
    offStart();
    offFinish();
});

watch(open, (isOpen) => {
    if (isOpen) {
        code.value = '';
        invalid.value = false;
        focus();
    }
});
watch(code, () => (invalid.value = false));
</script>

<template>
    <UModal v-model:open="open" :ui="{ content: 'max-w-[400px]' }">
        <template #header>
            <div class="flex items-center gap-2">
                <UIcon name="i-solar-qr-code-bold-duotone" class="size-5 text-primary" aria-hidden="true" />
                <h2 class="text-base font-semibold text-highlighted">Scan the guest's QR</h2>
            </div>
        </template>
        <template #body>
            <div class="flex flex-col items-center gap-3 rounded-card border border-dashed border-default bg-elevated/50 px-4 py-6 text-center" data-test="scan-ready">
                <UIcon :name="busy ? 'i-solar-restart-linear' : 'i-solar-scanner-bold-duotone'" class="size-10 text-primary" :class="busy ? 'animate-spin' : ''" aria-hidden="true" />
                <p class="text-sm font-medium text-highlighted" aria-live="polite">{{ busy ? 'Opening the booking…' : 'Ready to scan' }}</p>
                <p class="text-[13px] leading-5 text-muted">Point the scanner at the guest's QR. Their booking opens by itself.</p>
            </div>
            <form class="mt-4" @submit.prevent="submit">
                <UFormField label="Or type the code under the QR" name="code" :error="invalid ? 'A code looks like DGS-26-004127.' : undefined">
                    <UInput ref="input" v-model="code" placeholder="DGS-26-004127" class="w-full font-mono" autocomplete="off" spellcheck="false" :disabled="busy" />
                </UFormField>
            </form>
        </template>
        <template #footer>
            <div class="flex w-full justify-end gap-2">
                <UButton color="neutral" variant="ghost" label="Close" @click="open = false" />
                <UButton label="Open booking" :disabled="code.trim() === ''" :loading="busy" @click="submit" />
            </div>
        </template>
    </UModal>
</template>
