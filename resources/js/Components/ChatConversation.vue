<script setup lang="ts">
import { useIntervalFn } from '@vueuse/core';
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import { formatDateTime } from '@/Composables/useDateTime';
import { chatApi, type ChatMessage } from '@/Composables/useChat';

/**
 * One chat thread (Gab, 2026-12-02): the messages, newest at the bottom, and the composer —
 * one-tap quick replies, an optional room tag (a roomboy's rooms) and a text box. New messages
 * arrive by polling every `poll` seconds; what is on screen is marked read.
 */
const props = withDefaults(
    defineProps<{
        thread: string;
        quick: { key: string; label: string }[];
        rooms?: { id: number; number: string }[];
        poll?: number;
        /** Shows each sender's name (the group, or the desk reading a roomboy's thread). */
        names?: boolean;
    }>(),
    { rooms: () => [], poll: 5, names: true },
);

const emit = defineEmits<{ read: [] }>();

const messages = ref<ChatMessage[]>([]);
const loading = ref(true);
const sending = ref(false);
const error = ref<string | null>(null);
const body = ref('');
const roomId = ref<number | undefined>(undefined);
const list = ref<HTMLElement | null>(null);

const lastId = computed(() => messages.value.at(-1)?.id ?? 0);
const roomItems = computed(() => [{ label: 'No room', value: undefined }, ...props.rooms.map((r) => ({ label: `Room ${r.number}`, value: r.id }))]);

function scrollDown(): void {
    nextTick(() => list.value?.scrollTo({ top: list.value.scrollHeight }));
}

async function markRead(): Promise<void> {
    if (lastId.value > 0) {
        await chatApi.read(props.thread, lastId.value).catch(() => undefined);
        emit('read');
    }
}

function add(incoming: ChatMessage[]): void {
    const known = new Set(messages.value.map((m) => m.id));
    const fresh = incoming.filter((m) => !known.has(m.id));

    if (fresh.length) {
        messages.value = [...messages.value, ...fresh];
        scrollDown();
        void markRead();
    }
}

async function load(): Promise<void> {
    loading.value = true;
    messages.value = [];

    try {
        add((await chatApi.messages(props.thread)).messages);
        error.value = null;
    } catch (e) {
        error.value = (e as Error).message;
    } finally {
        loading.value = false;
    }
}

const { pause, resume } = useIntervalFn(async () => {
    if (!loading.value) {
        try {
            add((await chatApi.messages(props.thread, lastId.value)).messages);
        } catch {
            // The connection bar says when the server is away; the next tick tries again.
        }
    }
}, () => props.poll * 1000);

async function send(quick: string | null = null): Promise<void> {
    if (sending.value || (!quick && body.value.trim() === '')) {
        return;
    }

    sending.value = true;
    pause();

    try {
        add((await chatApi.send(props.thread, { quick, body: body.value.trim() || null, room_id: roomId.value ?? null })).messages);
        body.value = '';
        roomId.value = undefined;
        error.value = null;
    } catch (e) {
        error.value = (e as Error).message;
    } finally {
        sending.value = false;
        resume();
    }
}

function onKey(e: KeyboardEvent): void {
    // Enter sends; Shift+Enter starts a new line.
    if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        void send();
    }
}

onMounted(load);
watch(() => props.thread, load);
</script>

<template>
    <div class="flex h-full min-h-0 flex-col">
        <div ref="list" class="min-h-0 flex-1 space-y-2.5 overflow-y-auto px-4 py-4" aria-live="polite" data-chat-messages>
            <p v-if="loading" class="py-10 text-center text-sm text-muted">Loading messages…</p>
            <div v-else-if="messages.length === 0" class="flex flex-col items-center gap-2 py-12 text-center">
                <UIcon name="i-solar-chat-round-dots-bold-duotone" class="size-9 text-primary" aria-hidden="true" />
                <p class="text-sm font-medium text-highlighted">No messages yet</p>
                <p class="max-w-[260px] text-[13px] text-muted">Tap a quick message below or type one.</p>
            </div>
            <div v-for="m in messages" :key="m.id" class="flex flex-col" :class="m.mine ? 'items-end' : 'items-start'" :data-chat-message="m.id">
                <small v-if="!m.mine && names" class="mb-0.5 px-1 text-[11.5px] font-medium text-muted">
                    {{ m.by }}<span v-if="m.by_desk" class="text-primary"> · Front desk</span>
                </small>
                <div
                    class="max-w-[82%] rounded-2xl px-3.5 py-2 text-[14px] leading-5"
                    :class="m.mine ? 'rounded-br-md bg-primary text-inverted' : 'rounded-bl-md border border-default bg-elevated text-highlighted'"
                >
                    <b v-if="m.room" class="block text-[12px] font-semibold" :class="m.mine ? 'text-inverted/80' : 'text-primary'">Room {{ m.room }}</b>
                    <span v-if="m.quick" class="font-semibold">{{ m.quick }}</span>
                    <span v-if="m.quick && m.body"> · </span>
                    <span v-if="m.body" class="whitespace-pre-line">{{ m.body }}</span>
                </div>
                <small class="mt-0.5 px-1 text-[11px] text-dimmed">{{ formatDateTime(m.at, 'time') }}</small>
            </div>
        </div>

        <div class="border-t border-default bg-default px-3 pt-2.5 pb-3">
            <p v-if="error" class="mb-2 text-[13px] text-error" role="alert">{{ error }}</p>
            <div class="mb-2 flex gap-1.5 overflow-x-auto pb-0.5" data-chat-quick>
                <UButton
                    v-for="q in quick"
                    :key="q.key"
                    size="sm"
                    color="neutral"
                    variant="outline"
                    class="shrink-0 rounded-full"
                    :label="q.label"
                    :disabled="sending"
                    @click="send(q.key)"
                />
            </div>
            <div class="flex items-end gap-2">
                <USelect v-if="rooms.length" v-model="roomId" :items="roomItems" placeholder="Room" class="w-28 shrink-0" aria-label="About which room" />
                <UTextarea
                    v-model="body"
                    :rows="1"
                    autoresize
                    :maxrows="4"
                    :maxlength="500"
                    placeholder="Type a message"
                    class="min-w-0 flex-1"
                    aria-label="Message"
                    @keydown="onKey"
                />
                <UButton icon="i-solar-plain-bold-duotone" aria-label="Send" :loading="sending" :disabled="body.trim() === ''" @click="send()" />
            </div>
        </div>
    </div>
</template>
