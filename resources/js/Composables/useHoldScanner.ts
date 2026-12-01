import { router } from '@inertiajs/vue3';
import { onBeforeUnmount, onMounted } from 'vue';

/** A stay code as the kiosk prints it under the QR (30): DGS-26-004127. */
export const HOLD_CODE = /^[A-Z0-9]{2,6}-\d{2}-\d{6}$/i;

/**
 * A USB scanner types like a keyboard: the code in one quick burst, then Enter (some send Tab).
 * A person types far slower, so a key that comes more than `maxGap` ms after the one before
 * starts a new burst. Only a whole burst that is a stay code counts as a scan.
 */
export function createScanBuffer(maxGap = 50) {
    let buffer = '';
    let last = -Infinity;

    return {
        /** Feed one keydown; returns the scanned code when the burst ends in Enter or Tab. */
        push(key: string, at: number): string | null {
            const gap = at - last;
            last = at;

            if (key === 'Enter' || key === 'Tab') {
                const code = gap <= maxGap && HOLD_CODE.test(buffer) ? buffer.toUpperCase() : null;
                buffer = '';

                return code;
            }

            if (key.length !== 1) {
                // Shift for the capitals comes from the scanner too; it neither adds nor breaks a burst.
                return null;
            }

            buffer = gap <= maxGap ? buffer + key : key;

            return null;
        },
    };
}

/**
 * The guest's QR read on any front desk screen, no search box to click first (Gab, 2026-12-01).
 * The server decides where it goes (BoardController@scan): the confirm screen (7), the stay's
 * folio, or back here with a toast.
 */
export function useHoldScanner(): void {
    const scan = createScanBuffer();

    function onKey(e: KeyboardEvent): void {
        if (e.ctrlKey || e.altKey || e.metaKey) {
            return;
        }

        const code = scan.push(e.key, e.timeStamp);

        if (code) {
            // The Enter must not also submit a form the scan landed in.
            e.preventDefault();
            e.stopPropagation();
            router.get(route('holds.scan'), { code }, { preserveState: true, preserveScroll: true });
        }
    }

    onMounted(() => window.addEventListener('keydown', onKey, true));
    onBeforeUnmount(() => window.removeEventListener('keydown', onKey, true));
}
