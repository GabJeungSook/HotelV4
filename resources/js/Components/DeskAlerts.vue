<script setup lang="ts">
import { router } from '@inertiajs/vue3';
import { useIntervalFn } from '@vueuse/core';
import { useToast } from '@nuxt/ui/composables';
import { onMounted, ref } from 'vue';
import { chime } from '@/Composables/useChime';
import { formatDateTime } from '@/Composables/useDateTime';
import { type DeskAlert, type DueStay, dueAlerts, loadFired, saveFired } from '@/Composables/useDeskAlerts';

/**
 * Desk alerts, on every front desk page (Gab, 2026-12-07): a soft tone and a toast 15 minutes before
 * a room is due out, and a chime and a toast that stays until closed the moment it is overdue. The
 * toasts are built like the chat toast (title, one line, icon, an outline action) so they read as
 * one family. Renders nothing itself; see useDeskAlerts for the rules.
 */
const toast = useToast();
const stays = ref<DueStay[]>([]);
const warnMinutes = ref(15);
const poll = ref(30);
const offset = ref(0); // server clock − browser clock, in ms
const loaded = ref(false);
const stopped = ref(false);
let fired = new Map<string, number>();

async function load(): Promise<void> {
    if (stopped.value) {
        return;
    }

    try {
        const response = await fetch(route('desk.alerts'), { headers: { Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest' }, credentials: 'same-origin', cache: 'no-store' });

        if (response.status === 401 || response.status === 403) {
            stopped.value = true; // not on the open shift (or signed out): nothing to watch

            return;
        }

        if (!response.ok) {
            return;
        }

        const data = (await response.json()) as { now: string; warn_minutes: number; poll: number; stays: DueStay[] };
        offset.value = Date.parse(data.now) - Date.now();
        warnMinutes.value = data.warn_minutes;
        poll.value = data.poll;
        stays.value = data.stays;

        if (!loaded.value) {
            loaded.value = true;
            settleOnLoad();
        }
    } catch {
        // Offline: the connection bar says so; the alerts resume with the next answer.
    }
}

const now = (): number => Date.now() + offset.value;

/** On load, alerts that were already due are marked without noise; unseen overdue rooms get one quiet toast. */
function settleOnLoad(): void {
    const pending = dueAlerts(stays.value, now(), warnMinutes.value, new Set(fired.keys()));
    pending.forEach((a) => fired.set(a.key, now()));
    saveFired(fired);

    const over = pending.filter((a) => a.kind === 'overdue').map((a) => a.stay.room);

    if (over.length > 0) {
        toast.add({
            title: over.length === 1 ? `Room ${over[0]} is overdue` : `${over.length} rooms are overdue`,
            description: over.length === 1 ? 'Past its due-out time.' : `Rooms ${over.join(', ')}`,
            icon: 'i-solar-alarm-bold-duotone',
            color: 'error',
            duration: 10000,
            actions: [{ label: 'Open board', color: 'neutral', variant: 'outline', onClick: () => router.visit(route('board')) }],
        });
    }
}

function announce(alert: DeskAlert): void {
    const { stay } = alert;
    const open = { label: 'Open stay', color: 'neutral' as const, variant: 'outline' as const, onClick: () => router.visit(route('stays.show', stay.id)) };
    const at = formatDateTime(stay.due_out_at, 'time');

    chime(alert.kind);

    if (alert.kind === 'overdue') {
        toast.add({
            title: `Room ${stay.room} is overdue`,
            description: `${stay.guest} · was due out ${at}`,
            icon: 'i-solar-alarm-bold-duotone',
            color: 'error',
            duration: 0, // stays until someone closes it
            actions: [open],
        });

        return;
    }

    const minutes = Math.max(1, Math.round((Date.parse(stay.due_out_at) - now()) / 60_000));
    toast.add({
        title: `Room ${stay.room} due out in ${minutes} min`,
        description: `${stay.guest} · out ${at}`,
        icon: 'i-solar-clock-circle-bold-duotone',
        color: 'warning',
        duration: 10000,
        actions: [open],
    });
}

function tick(): void {
    if (!loaded.value || stopped.value) {
        return;
    }

    const alerts = dueAlerts(stays.value, now(), warnMinutes.value, new Set(fired.keys()));

    if (alerts.length === 0) {
        return;
    }

    alerts.forEach((a) => fired.set(a.key, now()));
    saveFired(fired);
    alerts.forEach(announce);
}

useIntervalFn(tick, 1000);
useIntervalFn(load, () => poll.value * 1000);
onMounted(() => {
    fired = loadFired(Date.now());
    void load();
});
</script>

<template>
    <span hidden aria-hidden="true" />
</template>
