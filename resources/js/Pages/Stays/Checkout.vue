<!-- Mockup 16 · 17 · 18 (the steps are Checkout/Returns, Settle and Done) -->
<script setup lang="ts">
import { router, useForm } from '@inertiajs/vue3';
import { computed, ref } from 'vue';
import ApprovalPin, { type Approver } from '@/Components/ApprovalPin.vue';
import type { PaymentMethodOption, PaymentValue } from '@/Components/PaymentFields.vue';
import { formatMoney } from '@/Composables/useMoney';
import StepBar from '@/Components/StepBar.vue';
import { useShared } from '@/Composables/useShared';
import FrontDeskLayout from '@/Layouts/FrontDeskLayout.vue';
import Done, { type DoneView } from './Checkout/Done.vue';
import Returns from './Checkout/Returns.vue';
import Settle, { type Settlement } from './Checkout/Settle.vue';

/**
 * Check-out wizard (16–18). Steps 1 and 2 are page state, not history entries; step 2 asks the
 * server for the bill with the step 1 answers (a partial reload of `screen`). "Check out guest"
 * saves everything in one CheckOutGuest transaction; a second press does nothing.
 */
const props = defineProps<{
    screen: {
        stay: { id: number; code: string; guest_name: string; room: string | null };
        done: DoneView | null;
        lost?: { key: number; remote: number };
        damage_products?: { id: number; name: string; price: number; stock: number | null }[];
        settle?: Settlement;
        methods?: PaymentMethodOption[];
        approvers?: Approver[];
    };
    /** Kiosk checkout: when on, the guest must have requested before the desk can settle. */
    gate: { enabled: boolean; requested: boolean };
}>();

const { flash, props: shared } = useShared();
// On a stale shift the guest can still leave (Gab, 2026-12-01); say so plainly, since the bar at
// the top says payments are stopped.
const stale = computed(() => shared.value.shift?.stale === true);
const starting = ref(false);
// With kiosk checkout on, settling is gated until a request exists (from the kiosk, or started here).
const needsRequest = computed(() => props.gate.enabled && !props.gate.requested && !props.screen.done);

function startCheckout(): void {
    router.post(route('stays.checkout.request', props.screen.stay.id), {}, { onStart: () => (starting.value = true), onFinish: () => (starting.value = false) });
}
const step = ref<1 | 2>(1);
const key = ref<boolean | null>(null);
const remote = ref<boolean | null>(null);
const damages = ref<Record<string, number>>({});
const claimed = ref<boolean | null>(null);
const loading = ref(false);
const pay = ref<PaymentValue>({ method: props.screen.methods?.[0]?.value ?? 'cash', amount: 0, reference_no: '', keep_change: false });
const form = useForm({});

const current = computed(() => (props.screen.done ? 3 : step.value));
const settle = computed(() => props.screen.settle);
const answered = computed(() => key.value !== null && remote.value !== null);
const depositAnswered = computed(() => !settle.value || settle.value.return <= 0 || claimed.value !== null);
const covered = computed(() => !settle.value || settle.value.balance <= 0 || pay.value.amount >= settle.value.balance);
const canCheckOut = computed(() => !loading.value && depositAnswered.value && covered.value);
// A GCash/card deposit handed back in cash needs a supervisor PIN (Gab, 2026-12-01).
const needsPin = computed(() => (claimed.value ?? true) && (settle.value?.return ?? 0) > 0 && (settle.value?.noncash_refund ?? 0) > 0);
const approving = ref(false);
const attempt = ref(0);
const pinError = ref<string | undefined>();
const error = computed(() => (approving.value ? undefined : flash.value.error?.message));

function next(): void {
    loading.value = true;
    router.reload({
        only: ['screen'],
        data: { key: key.value ? 1 : 0, remote: remote.value ? 1 : 0, damages: damages.value },
        onSuccess: () => {
            step.value = 2;
            pay.value.amount = settle.value?.balance && settle.value.balance > 0 ? settle.value.balance : 0;
        },
        onFinish: () => (loading.value = false),
    });
}

function submit(): void {
    if (needsPin.value) {
        pinError.value = undefined;
        approving.value = true;

        return;
    }

    checkOut();
}

function checkOut(approval: { approver_id: number; pin: string } | null = null): void {
    const balance = settle.value?.balance ?? 0;

    form.transform(() => ({
        key_returned: key.value,
        remote_returned: remote.value,
        damages: damages.value,
        deposit_claimed: claimed.value ?? true,
        ...(balance > 0 ? { method: pay.value.method, amount: pay.value.amount, reference_no: pay.value.reference_no.trim() || null } : {}),
        ...(approval ?? {}),
    })).post(route('stays.checkout.store', props.screen.stay.id), {
        preserveScroll: true,
        replace: true,
        onSuccess: (page) => {
            if (!approval) {
                return;
            }

            const e = (page.flash as { error?: { code: string; message: string } } | undefined)?.error;

            if (!e) {
                approving.value = false;

                return;
            }

            pinError.value = e.code === 'pin_invalid' ? 'PIN not recognised' : e.message;
            attempt.value++;
        },
    });
}
</script>

<template>
    <FrontDeskLayout current="board" :title="`Check out — Room ${screen.stay.room ?? ''} · ${screen.stay.guest_name}`">
        <StepBar class="no-print mb-4" :steps="['Items returned', 'Settle', 'Done']" :current="current" />
        <UAlert v-if="error && current !== 3" class="mb-4" color="error" variant="subtle" icon="i-solar-danger-triangle-bold-duotone" :description="error" />
        <UAlert
            v-if="stale"
            class="mb-4"
            color="warning"
            variant="subtle"
            icon="i-solar-clock-circle-bold-duotone"
            title="The shift is past its end"
            description="You can still check this guest out and take what they owe. Close the shift as soon as they leave."
            data-test="stale-checkout"
        />

        <template v-if="screen.done">
            <Done :stay-id="screen.stay.id" :room="screen.stay.room" :guest="screen.stay.guest_name" :code="screen.stay.code" :done="screen.done" />
        </template>

        <!-- Kiosk checkout on: the guest hasn't requested yet. The desk can start it for a walk-up. -->
        <div v-else-if="needsRequest" class="rounded-card border border-default bg-default p-6">
            <div class="flex items-start gap-3">
                <UIcon name="i-solar-logout-3-bold-duotone" class="mt-0.5 size-6 shrink-0 text-info" />
                <div>
                    <h2 class="text-base font-semibold text-highlighted">Waiting for the guest to check out at the kiosk</h2>
                    <p class="mt-1 text-sm text-muted">
                        This branch runs kiosk checkout, so the guest checks out at the lobby kiosk first and the request appears on the board. If the guest came straight to the desk, start the checkout here.
                    </p>
                </div>
            </div>
            <div class="mt-5 flex justify-end gap-2">
                <UButton color="neutral" variant="ghost" label="Back to account" @click="router.visit(route('stays.show', screen.stay.id))" />
                <UButton label="Start checkout" icon="i-solar-logout-3-linear" :loading="starting" @click="startCheckout" />
            </div>
        </div>

        <form v-else-if="step === 1" @submit.prevent="answered && next()">
            <Returns v-model:key-returned="key" v-model:remote-returned="remote" v-model:damages="damages" :lost="screen.lost ?? { key: 0, remote: 0 }" :products="screen.damage_products ?? []" />
            <div class="mt-4 flex justify-end gap-2">
                <UButton color="neutral" variant="ghost" label="Back to account" @click="router.visit(route('stays.show', screen.stay.id))" />
                <UButton label="Next: settle" :disabled="!answered" :loading="loading" type="submit" />
            </div>
        </form>
        <form v-else-if="settle" @submit.prevent="canCheckOut && submit()">
            <Settle v-model:payment="pay" v-model:claimed="claimed" :settle="settle" :methods="screen.methods ?? []" :loading="loading" />
            <div class="mt-4 flex justify-end gap-2">
                <UButton color="neutral" variant="ghost" label="Back" @click="step = 1" />
                <UButton :label="needsPin ? 'Check out guest — needs approval' : 'Check out guest'" :icon="needsPin ? 'i-solar-lock-bold-duotone' : undefined" :disabled="!canCheckOut" :loading="form.processing" type="submit" />
            </div>
        </form>
        <ApprovalPin
            v-model:open="approving"
            :summary="`Hand back ${formatMoney(settle?.noncash_refund ?? 0)} in cash for a deposit paid by GCash or card`"
            :approvers="screen.approvers ?? []"
            :error="pinError"
            :locked="shared.pinLocked"
            :processing="form.processing"
            :attempt="attempt"
            @approve="checkOut"
        />
    </FrontDeskLayout>
</template>
