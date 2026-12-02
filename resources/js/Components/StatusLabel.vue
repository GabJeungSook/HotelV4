<script setup lang="ts">
import { computed } from 'vue';
import { type Tone, toneTextClass } from '@/types/ui';

/**
 * A status as a solid pill (Gab, 2026-12-02, replacing the dot + coloured text of v7): green for a
 * good state, red for a bad one, amber with dark text for a warning, slate for info, light grey for
 * neutral. Words are set in small capitals; a label with numbers in it (a time, a countdown) keeps
 * its own case so "5 h 54 m left" stays readable. `lg` (the kiosk's big focal label) stays plain
 * coloured text: a pill that size would shout.
 */
const props = withDefaults(
    defineProps<{
        label?: string;
        tone?: Tone;
        size?: 'md' | 'lg';
        /** Kept for callers of the old dot style; the pill has no dot. */
        dot?: boolean;
    }>(),
    { label: undefined, tone: 'neutral', size: 'md', dot: undefined },
);

const PILL: Record<Tone, { bg: string; fg: string }> = {
    ok: { bg: 'var(--hm-pill-ok)', fg: '#fff' },
    bad: { bg: 'var(--hm-pill-bad)', fg: '#fff' },
    warn: { bg: 'var(--hm-pill-warn)', fg: 'var(--hm-pill-warn-ink)' },
    info: { bg: 'var(--hm-pill-info)', fg: '#fff' },
    neutral: { bg: 'var(--hm-pill-neutral)', fg: 'var(--hm-pill-neutral-ink)' },
    primary: { bg: 'var(--hm-primary)', fg: '#fff' },
    violet: { bg: 'var(--hm-violet)', fg: '#fff' },
    clay: { bg: 'var(--hm-clay)', fg: '#fff' },
};

const caps = computed(() => !/\d/.test(props.label ?? ''));
const style = computed(() => (props.size === 'lg' ? undefined : { backgroundColor: PILL[props.tone].bg, color: PILL[props.tone].fg }));
</script>

<template>
    <span
        v-if="size === 'lg'"
        data-status-label
        :data-tone="tone"
        class="inline-flex items-center gap-2 text-[28px] leading-9 font-semibold whitespace-nowrap tabular"
        :class="toneTextClass[tone]"
    >
        <slot>{{ label }}</slot>
    </span>
    <span
        v-else
        data-status-label
        :data-tone="tone"
        class="inline-flex items-center rounded-full px-2.5 py-[3px] text-[10.5px] leading-[14px] font-semibold whitespace-nowrap tabular"
        :class="caps ? 'tracking-[0.06em] uppercase' : ''"
        :style="style"
    >
        <slot>{{ label }}</slot>
    </span>
</template>
