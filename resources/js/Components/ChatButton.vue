<script setup lang="ts">
import { useIntervalFn } from '@vueuse/core';
import { useToast } from '@nuxt/ui/composables';
import { computed, onMounted, ref } from 'vue';
import ChatConversation from '@/Components/ChatConversation.vue';
import { formatDateTime } from '@/Composables/useDateTime';
import StatusLabel from '@/Components/StatusLabel.vue';
import { chatApi, chime, type ChatPresence, type ChatSummary, type ChatThreads } from '@/Composables/useChat';
import { useConfirmDialog } from '@/Composables/useConfirmDialog';
import type { Tone } from '@/types/ui';

/**
 * The front desk's chat with the roomboys (Gab, 2026-12-02): a top-bar button with the unread
 * count, checked every few seconds. A new message plays a chime and shows a toast with Reply.
 * The side panel lists "Everyone" and each roomboy, and opens a thread to read and answer
 * without leaving the page.
 */
const toast = useToast();
const summary = ref<ChatSummary>({ unread: 0, latest: null });
const data = ref<ChatThreads | null>(null);
const open = ref(false);
const thread = ref<string | null>(null);
const seenLatest = ref<number | null>(null);

const badge = computed(() => (summary.value.unread > 9 ? '9+' : String(summary.value.unread)));
const current = computed(() => data.value?.threads.find((t) => t.key === thread.value) ?? null);

// Each roomboy's status (Gab, 2026-12-07): green online, amber on duty but not heard from, grey off duty.
const presenceTone: Record<ChatPresence['state'], Tone> = { online: 'ok', unreachable: 'warn', off: 'neutral' };
const presenceDot: Record<ChatPresence['state'], string> = { online: 'bg-(--hm-ok)', unreachable: 'bg-(--hm-warn)', off: 'bg-(--hm-grey)' };
function presenceText(p: ChatPresence): string {
    if (p.state === 'online') {
        return 'Online';
    }

    if (p.state === 'unreachable') {
        return p.last_seen_at ? `On duty · not reachable · seen ${formatDateTime(p.last_seen_at, 'time')}` : 'On duty · not reachable';
    }

    return 'Off duty';
}

const confirm = useConfirmDialog();
const settingOff = ref(false);

async function setOffDuty(): Promise<void> {
    const t = current.value;

    if (!t?.presence || t.presence.state === 'off') {
        return;
    }

    const ok = await confirm({
        title: `Set ${t.title} off duty?`,
        description: 'Their phone stops getting rooms and alerts. They can go on duty again themselves.',
        confirmLabel: 'Set off duty',
        cancelLabel: 'Cancel',
    });

    if (!ok) {
        return;
    }

    settingOff.value = true;
    try {
        const res = await chatApi.offDuty(t.key);
        if (data.value) {
            data.value = { ...data.value, threads: res.threads };
        }
        toast.add({ title: res.message, icon: 'i-solar-user-cross-bold-duotone', color: 'neutral' });
    } catch (e) {
        toast.add({ title: (e as Error).message, color: 'error' });
    } finally {
        settingOff.value = false;
    }
}

async function refreshThreads(): Promise<void> {
    data.value = await chatApi.threads().catch(() => data.value);
}

async function check(): Promise<void> {
    const next = await chatApi.summary().catch(() => null);

    if (!next) {
        return;
    }

    const latest = next.latest;

    // Announce a message once, unless its thread is open on screen.
    if (latest && seenLatest.value !== null && latest.id > seenLatest.value && !(open.value && thread.value === latest.thread)) {
        chime();
        toast.add({
            title: `${latest.by}${latest.room ? ` · Room ${latest.room}` : ''}`,
            description: latest.text,
            icon: 'i-solar-chat-round-dots-bold-duotone',
            color: 'info',
            duration: 10000,
            actions: [{ label: 'Reply', color: 'neutral', variant: 'outline', onClick: () => openThread(latest.thread) }],
        });
    }

    seenLatest.value = Math.max(seenLatest.value ?? 0, latest?.id ?? 0);
    summary.value = next;

    if (open.value) {
        void refreshThreads();
    }
}

const poll = computed(() => (data.value?.poll ?? 5) * 1000);
useIntervalFn(check, poll);
onMounted(check);

async function openPanel(): Promise<void> {
    open.value = true;
    await refreshThreads();
}

async function openThread(key: string): Promise<void> {
    open.value = true;
    thread.value = key;

    if (!data.value) {
        await refreshThreads();
    }
}

function onRead(): void {
    void check();
}
</script>

<template>
    <button
        type="button"
        class="hm-focus relative grid size-[34px] shrink-0 place-items-center rounded-lg border border-default bg-default text-muted hover:bg-elevated"
        :aria-label="summary.unread > 0 ? `Messages from housekeeping, ${summary.unread} unread` : 'Messages from housekeeping'"
        data-chat-button
        @click="openPanel"
    >
        <UIcon name="i-solar-chat-round-dots-bold-duotone" class="size-4" aria-hidden="true" />
        <span
            v-if="summary.unread > 0"
            class="absolute -top-1.5 -right-1.5 grid h-[17px] min-w-[17px] place-items-center rounded-full bg-bad px-1 text-[10px] leading-none font-semibold text-on-primary ring-2 ring-default"
        >{{ badge }}</span>
    </button>

    <USlideover v-model:open="open" side="right" :ui="{ content: 'max-w-[420px]', body: 'p-0 sm:p-0 flex flex-col min-h-0' }">
        <template #header>
            <div class="flex w-full items-center gap-2">
                <UButton v-if="thread" color="neutral" variant="ghost" size="sm" icon="i-solar-alt-arrow-left-linear" aria-label="All conversations" @click="thread = null" />
                <div class="min-w-0 flex-1">
                    <h2 class="truncate text-base font-semibold text-highlighted">{{ current ? current.title : 'Housekeeping chat' }}</h2>
                    <p v-if="current?.presence" class="flex min-w-0 items-center gap-1.5 truncate text-xs text-muted" data-chat-presence>
                        <StatusLabel :tone="presenceTone[current.presence.state]" :label="presenceText(current.presence)" />
                        <span class="truncate">· {{ current.subtitle }}</span>
                    </p>
                    <p v-else class="truncate text-xs text-muted">{{ current ? current.subtitle : 'Messages with the roomboys' }}</p>
                </div>
                <UButton
                    v-if="current?.presence && current.presence.state !== 'off'"
                    color="neutral"
                    variant="outline"
                    size="xs"
                    label="Set off duty"
                    :loading="settingOff"
                    data-test="set-off-duty"
                    @click="setOffDuty"
                />
                <UButton color="neutral" variant="ghost" size="sm" icon="i-solar-close-circle-linear" aria-label="Close" @click="open = false" />
            </div>
        </template>
        <template #body>
            <ChatConversation
                v-if="thread && data"
                :key="thread"
                :thread="thread"
                :quick="data.quick"
                :poll="data.poll"
                class="min-h-0 flex-1"
                @read="onRead"
            />
            <div v-else class="min-h-0 flex-1 divide-y divide-default overflow-y-auto" data-chat-threads>
                <p v-if="!data" class="py-10 text-center text-sm text-muted">Loading…</p>
                <button
                    v-for="t in data?.threads ?? []"
                    :key="t.key"
                    type="button"
                    class="hm-focus flex w-full items-center gap-3 px-4 py-3 text-left hover:bg-elevated"
                    :data-chat-thread="t.key"
                    @click="thread = t.key"
                >
                    <span class="relative grid size-10 shrink-0 place-items-center rounded-full" :class="t.key === 'group' ? 'bg-primary-50 text-primary' : 'bg-elevated text-muted'" aria-hidden="true">
                        <UIcon :name="t.key === 'group' ? 'i-solar-users-group-rounded-bold-duotone' : 'i-solar-user-bold-duotone'" class="size-5" />
                        <span v-if="t.presence" class="absolute right-0 bottom-0 size-3 rounded-full ring-2 ring-(--ui-bg)" :class="presenceDot[t.presence.state]" />
                    </span>
                    <span class="min-w-0 flex-1">
                        <span class="flex items-baseline justify-between gap-2">
                            <b class="truncate text-[14px] font-semibold text-highlighted">{{ t.title }}</b>
                            <small v-if="t.last" class="shrink-0 text-[11px] text-dimmed">{{ formatDateTime(t.last.at, 'time') }}</small>
                        </span>
                        <span v-if="t.presence" class="mt-0.5 block" :data-presence="t.presence.state">
                            <StatusLabel :tone="presenceTone[t.presence.state]" :label="presenceText(t.presence)" />
                        </span>
                        <span class="flex items-center justify-between gap-2">
                            <small class="truncate text-[12.5px]" :class="t.unread ? 'font-medium text-highlighted' : 'text-muted'">
                                {{ t.last ? `${t.last.mine ? 'You: ' : ''}${t.last.room ? `Room ${t.last.room} · ` : ''}${t.last.text}` : t.subtitle }}
                            </small>
                            <span v-if="t.unread" class="grid h-[18px] min-w-[18px] shrink-0 place-items-center rounded-full bg-primary px-1 text-[10.5px] font-semibold text-inverted">{{ t.unread }}</span>
                        </span>
                    </span>
                </button>
            </div>
        </template>
    </USlideover>
</template>
