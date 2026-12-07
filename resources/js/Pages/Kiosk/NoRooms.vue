<!-- Mockup 31 -->
<script setup lang="ts">
import EmptyState from '@/Components/EmptyState.vue';
import HomiLogo from '@/Components/HomiLogo.vue';

/**
 * No Vacancy (31): shown on /kiosk while no room is free in any type, worded so a guest knows at a glance. The welcome page checks again
 * every 20 s and shows the welcome screen (27) as soon as a room opens up; "Check again" asks now.
 */
defineEmits<{ check: [] }>();
</script>

<template>
    <HomiLogo variant="blue" :width="124" :height="38" />
    <div class="flex flex-1 flex-col items-center justify-center" data-test="kiosk-no-rooms">
        <EmptyState
            size="kiosk"
            icon="i-solar-bed-bold-duotone"
            title="No Vacancy"
            text="All our rooms are taken right now. Rooms open up as guests leave, so please ask the front desk for the next available room."
            action-label="Check again"
            @action="$emit('check')"
        />
    </div>
</template>
