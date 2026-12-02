<script setup lang="ts">
/**
 * The Edit button on a list row (Gab, 2026-12-02): amber, so it reads as an action at a glance
 * instead of a pale ghost. Everything else (click, size) passes through to UButton.
 */
withDefaults(defineProps<{ label?: string; size?: 'xs' | 'sm' | 'md' }>(), { label: 'Edit', size: 'sm' });
</script>

<template>
    <UButton :size="size" icon="i-solar-pen-2-linear" :label="label" class="edit-btn border-0 font-semibold" data-edit-button />
</template>

<style scoped>
.edit-btn {
    background-color: var(--hm-amber);
    color: var(--hm-amber-ink);
}
.edit-btn:hover,
.edit-btn:focus-visible {
    background-color: var(--hm-amber-hover);
}
</style>
