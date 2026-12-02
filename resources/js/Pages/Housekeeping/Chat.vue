<script setup lang="ts">
import { useIntervalFn } from '@vueuse/core';
import { computed, onMounted, ref } from 'vue';
import ChatConversation from '@/Components/ChatConversation.vue';
import { chatApi, type ChatThreads } from '@/Composables/useChat';
import PhoneLayout from '@/Layouts/PhoneLayout.vue';

/**
 * The roomboy's chat (Gab, 2026-12-02): "Front desk" (just them and the desk) and "Everyone" (all
 * housekeepers and the desk). Quick messages can be tagged with a room on their floors.
 */
const props = defineProps<{ poll: number }>();

const data = ref<ChatThreads | null>(null);
const thread = ref<string | null>(null);
const error = ref<string | null>(null);

async function load(): Promise<void> {
    try {
        data.value = await chatApi.threads();
        thread.value ??= data.value.threads[0]?.key ?? null;
        error.value = null;
    } catch (e) {
        error.value = (e as Error).message;
    }
}

// Keeps the other tab's unread count current.
useIntervalFn(load, () => props.poll * 1000);
onMounted(load);

const current = computed(() => data.value?.threads.find((t) => t.key === thread.value) ?? null);
</script>

<template>
    <PhoneLayout title="Chat" :subtitle="current?.subtitle" current="chat">
        <UAlert v-if="error" color="error" variant="subtle" icon="i-solar-danger-triangle-bold-duotone" :description="error" />

        <div v-if="data" class="grid grid-cols-2 gap-1 rounded-xl border border-default bg-default p-1" role="tablist" aria-label="Conversations">
            <button
                v-for="t in data.threads"
                :key="t.key"
                type="button"
                role="tab"
                :aria-selected="thread === t.key"
                class="flex h-11 items-center justify-center gap-1.5 rounded-lg text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-primary"
                :class="thread === t.key ? 'bg-primary text-inverted' : 'text-muted hover:bg-elevated'"
                @click="thread = t.key"
            >
                {{ t.title }}
                <span v-if="t.unread && thread !== t.key" class="grid h-[18px] min-w-[18px] place-items-center rounded-full bg-bad px-1 text-[10.5px] font-semibold text-on-primary">{{ t.unread }}</span>
            </button>
        </div>

        <div v-if="data && thread" class="h-[calc(100dvh-10.5rem)] min-h-[420px] overflow-hidden rounded-xl border border-default bg-default">
            <ChatConversation :key="thread" :thread="thread" :quick="data.quick" :rooms="data.rooms" :poll="data.poll" :names="thread === 'group'" class="h-full" @read="load" />
        </div>
    </PhoneLayout>
</template>
