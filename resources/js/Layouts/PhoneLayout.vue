<script setup lang="ts">
import { Link } from '@inertiajs/vue3';
import { useIntervalFn } from '@vueuse/core';
import { onMounted, ref } from 'vue';
import ConnectionBar from '@/Components/ConnectionBar.vue';
import ServerErrorDialog from '@/Components/ServerErrorDialog.vue';
import { chatApi, chime } from '@/Composables/useChat';
import { useFlashToast } from '@/Composables/useFlashToast';

/**
 * Housekeeper phone layout, 360 px and wider (DESIGN_SYSTEM §0, §6.9): a white header with a 1 px
 * line ("Cleaning" adds a 3 px violet top edge) and two links (queue, my cleans), then one column
 * with 12 px padding, and a floating chat button bottom right. Follows the colour mode.
 * Owns the connection bar (50) and the flash toasts, like the desktop layouts.
 */
const props = withDefaults(
    defineProps<{
        title: string;
        subtitle?: string;
        tone?: 'primary' | 'violet';
        current?: 'queue' | 'history' | 'chat';
    }>(),
    { subtitle: undefined, tone: 'primary', current: 'queue' },
);

useFlashToast();

const links = [
    { key: 'queue', label: 'Queue', href: '/housekeeping' },
    { key: 'history', label: 'My cleans', href: '/housekeeping/history' },
];

// Unread chat from the front desk (Gab, 2026-12-02): a count on the chat button and a chime when a new
// message comes in, checked every 5 seconds on every housekeeping page.
const unread = ref(0);
let seen: number | null = null;

async function checkChat(): Promise<void> {
    const next = await chatApi.summary().catch(() => null);

    if (!next) {
        return;
    }

    const latest = next.latest?.id ?? 0;

    if (seen !== null && latest > seen && props.current !== 'chat') {
        chime();
    }

    seen = Math.max(seen ?? 0, latest);
    unread.value = next.unread;
}

useIntervalFn(checkChat, 5000);
onMounted(checkChat);
</script>

<template>
    <div class="min-h-dvh bg-muted text-base leading-6 text-default">
        <ConnectionBar />
        <ServerErrorDialog />
        <header data-shell class="border-b border-default bg-default px-4 py-3.5 text-highlighted" :class="tone === 'violet' ? 'shadow-[inset_0_3px_0_var(--hm-violet)]' : ''">
            <div class="mx-auto flex max-w-xl items-start justify-between gap-3">
                <div class="min-w-0">
                    <h1 class="truncate text-lg leading-6 font-semibold">{{ title }}</h1>
                    <p v-if="subtitle" class="truncate text-[13px] leading-[18px] text-muted">{{ subtitle }}</p>
                </div>
                <nav aria-label="Housekeeping" class="flex shrink-0 gap-1">
                    <Link
                        v-for="link in links"
                        :key="link.key"
                        :href="link.href"
                        class="flex h-12 items-center rounded-lg px-3 text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-primary"
                        :class="current === link.key ? 'bg-nav-active text-highlighted' : 'text-muted hover:bg-elevated'"
                        :aria-current="current === link.key ? 'page' : undefined"
                        >{{ link.label }}</Link
                    >
                </nav>
            </div>
        </header>
        <main class="mx-auto flex max-w-xl flex-col gap-3 p-3" :class="current === 'chat' ? '' : 'pb-24'"><slot /></main>

        <!-- Chat with the front desk, floating over every housekeeping page but the chat itself. -->
        <Link
            v-if="current !== 'chat'"
            href="/housekeeping/chat"
            class="fixed right-4 bottom-[max(1rem,env(safe-area-inset-bottom))] z-40 grid size-14 place-items-center rounded-full border-2 border-default bg-primary text-inverted shadow-lg outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2 active:scale-95"
            :aria-label="unread > 0 ? `Chat with the front desk, ${unread} unread` : 'Chat with the front desk'"
            data-chat-fab
        >
            <UIcon name="i-solar-chat-round-dots-bold" class="size-6" aria-hidden="true" />
            <span
                v-if="unread > 0"
                class="absolute -top-1 -right-1 grid h-[22px] min-w-[22px] place-items-center rounded-full border-2 border-default bg-bad px-1 text-[11px] font-semibold text-on-primary"
                data-chat-unread
                >{{ unread > 9 ? '9+' : unread }}</span
            >
        </Link>
    </div>
</template>
