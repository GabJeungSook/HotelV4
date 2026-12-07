<!-- Mockup 32 (queue) and 35 (nothing to clean) -->
<script setup lang="ts">
import { router } from '@inertiajs/vue3';
import { computed, onMounted, ref } from 'vue';
import EmptyState from '@/Components/EmptyState.vue';
import TaskCard from '@/Components/TaskCard.vue';
import { useConfirmDialog } from '@/Composables/useConfirmDialog';
import { formatDateTime } from '@/Composables/useDateTime';
import { usePolling } from '@/Composables/usePolling';
import { useShared } from '@/Composables/useShared';
import PhoneLayout from '@/Layouts/PhoneLayout.vue';

/**
 * The housekeeper's queue (32) and its empty state (35), APP_FLOW §4.17. Oldest check-out first
 * on the user's floors; only as many rooms as there are housekeepers online can be started, so
 * nobody skips ahead. It reloads every 20 seconds (each load is the last_seen_at heartbeat).
 * The On duty / Off duty switch sits on top (Gab, 2026-12-07): off duty, no room can be started
 * and the roomboy does not count as online; a session ends by itself after max_duty_hours.
 */
interface Task {
    id: number;
    room: string;
    type: string | null;
    detail: string;
    waiting_minutes: number;
    urgent: boolean;
    tone: 'neutral' | 'warn' | 'bad';
    startable: boolean;
    next_in_line: boolean;
}

const props = defineProps<{
    user_name: string;
    floors: string;
    online: number;
    on_duty: boolean;
    on_duty_since: string | null;
    max_duty_hours: number;
    tasks: Task[];
    current: { id: number; room: string; started_at: string | null } | null;
    others: { room: string | null; by: string; started_at: string | null }[];
}>();

const { refresh } = usePolling(['tasks', 'online', 'current', 'others', 'on_duty', 'on_duty_since'], 20);
// Browser Back restores this page from history with old props (a room started meanwhile would
// still offer "Start cleaning"), so ask the server again as soon as the page is shown.
onMounted(refresh);

const { flash } = useShared();
const starting = ref<number | null>(null);
const error = computed(() => flash.value.error?.message);
const subtitle = computed(() => {
    if (!props.on_duty) {
        return `${props.user_name} · off duty`;
    }

    return props.tasks.length ? `${props.user_name} · ${props.online} ${props.online === 1 ? 'housekeeper' : 'housekeepers'} on duty` : props.user_name;
});

const confirm = useConfirmDialog();
const switching = ref(false);

async function setDuty(on: boolean): Promise<void> {
    if (!on) {
        const ok = await confirm({
            title: 'Go off duty?',
            description: 'You stop getting rooms and the front desk sees you as off duty.',
            confirmLabel: 'Go off duty',
            cancelLabel: 'Stay on duty',
        });

        if (!ok) {
            return;
        }
    }

    switching.value = true;
    router.post(route('housekeeping.duty'), { on }, { preserveScroll: true, onFinish: () => (switching.value = false) });
}

// Asked first, so a Start tapped by mistake does not lock the roomboy to the wrong room
// (Gab, 2026-12-02). One that slips through can still be undone for 2 minutes.
async function start(task: Task): Promise<void> {
    const ok = await confirm({
        title: `Start cleaning Room ${task.room}?`,
        description: 'You cannot start another room until you finish this one.',
        confirmLabel: 'Start cleaning',
        cancelLabel: 'Not yet',
    });

    if (!ok) {
        return;
    }

    starting.value = task.id;
    router.post(route('housekeeping.start', task.id), {}, { preserveScroll: true, onFinish: () => (starting.value = null) });
}
</script>

<template>
    <PhoneLayout :title="`To clean · ${floors}`" :subtitle="subtitle" current="queue">
        <UAlert v-if="error" color="error" variant="subtle" icon="i-solar-danger-triangle-bold-duotone" :description="error" />

        <article v-if="!on_duty" class="rounded-[10px] border border-default bg-default p-3.5" data-off-duty>
            <p class="flex items-center gap-2 text-[15px] font-semibold text-highlighted">
                <span class="size-2 rounded-full bg-(--hm-grey)" aria-hidden="true" />You're off duty
            </p>
            <p class="mt-1 text-[13px] leading-[18px] text-muted">Go on duty to start rooms and get alerts. You go off duty by yourself after {{ max_duty_hours }} hours.</p>
            <UButton class="mt-3 h-12 justify-center" size="xl" block icon="i-solar-play-circle-bold-duotone" label="Go on duty" :loading="switching" data-test="go-on-duty" @click="setDuty(true)" />
        </article>
        <div v-else class="flex items-center justify-between gap-2 rounded-[10px] border border-default bg-default px-3.5 py-2.5" data-on-duty>
            <span class="flex items-center gap-2 text-[13px] text-default">
                <span class="size-2 rounded-full bg-(--hm-ok)" aria-hidden="true" />
                <span><b class="font-semibold text-ok">On duty</b><template v-if="on_duty_since"> since {{ formatDateTime(on_duty_since, 'time') }}</template></span>
            </span>
            <UButton size="sm" color="neutral" variant="outline" label="Off duty" :disabled="!!current" :loading="switching" data-test="go-off-duty" @click="setDuty(false)" />
        </div>

        <article v-if="current" class="rounded-[10px] border border-violet-line bg-violet-50 p-3.5" data-current-task>
            <div class="flex items-center gap-3">
                <span class="flex size-11 shrink-0 items-center justify-center rounded-[10px] bg-violet-50 text-violet">
                    <UIcon name="i-solar-broom-bold-duotone" class="size-6" />
                </span>
                <div class="min-w-0 flex-1">
                    <b class="block text-xl leading-6 font-semibold text-highlighted tabular">Cleaning Room {{ current.room }}</b>
                    <p v-if="current.started_at" class="text-[13px] leading-[18px] text-violet">Started {{ formatDateTime(current.started_at, 'time') }} · finish it before starting another</p>
                </div>
            </div>
            <UButton class="mt-3 h-12 justify-center" size="xl" block :to="route('housekeeping.show', current.id)" :label="`Back to Room ${current.room}`" />
        </article>

        <section v-if="others.length" class="rounded-[10px] border border-default bg-default p-3" data-others-cleaning>
            <p class="mb-2 flex items-center gap-1.5 text-[13px] font-semibold text-muted">
                <UIcon name="i-solar-broom-bold-duotone" class="size-4 text-violet" />Being cleaned now
            </p>
            <ul class="flex flex-col gap-1.5">
                <li v-for="o in others" :key="`${o.room}-${o.by}`" class="flex items-center justify-between gap-2 text-[13px]">
                    <span class="font-medium text-highlighted tabular">Room {{ o.room }}</span>
                    <span class="truncate text-muted">{{ o.by }}<template v-if="o.started_at"> · {{ formatDateTime(o.started_at, 'time') }}</template></span>
                </li>
            </ul>
        </section>

        <TaskCard
            v-for="t in tasks"
            :key="t.id"
            :room="t.room"
            :waiting-minutes="t.waiting_minutes"
            :tone="t.tone"
            :detail="t.detail"
            :startable="t.startable"
            :urgent="t.urgent"
            :next-in-line="t.next_in_line"
            :processing="starting === t.id"
            @start="start(t)"
        />

        <EmptyState
            v-if="!tasks.length && !current && !others.length"
            class="mt-16"
            icon="i-solar-broom-bold-duotone"
            title="All rooms are clean"
            text="New rooms show up here as soon as a guest checks out."
        />
    </PhoneLayout>
</template>
