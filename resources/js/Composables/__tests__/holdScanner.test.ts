import { describe, expect, it } from 'vitest';
import { createScanBuffer } from '../useHoldScanner';

/** Types `text` then `end` with `gap` ms between keys, as a scanner (fast) or a person (slow). */
function type(buffer: ReturnType<typeof createScanBuffer>, text: string, gap: number, end = 'Enter', start = 1000): string | null {
    let at = start;
    let result: string | null = null;

    for (const key of [...text, end]) {
        at += gap;
        result = buffer.push(key, at);
    }

    return result;
}

describe('createScanBuffer', () => {
    it('reads a code a scanner types in one quick burst, ending in Enter or Tab', () => {
        expect(type(createScanBuffer(), 'DGS-26-004127', 8)).toBe('DGS-26-004127');
        expect(type(createScanBuffer(), 'dgs-26-004127', 8, 'Tab')).toBe('DGS-26-004127');
    });

    it('ignores Shift between the capitals', () => {
        const buffer = createScanBuffer();
        let at = 0;
        let result: string | null = null;

        for (const key of ['Shift', 'D', 'Shift', 'G', 'Shift', 'S', ...'-26-004127', 'Enter']) {
            at += 5;
            result = buffer.push(key, at);
        }

        expect(result).toBe('DGS-26-004127');
    });

    it('leaves a person typing alone, and anything that is not a stay code', () => {
        expect(type(createScanBuffer(), 'DGS-26-004127', 120)).toBeNull();
        expect(type(createScanBuffer(), 'Carlo Dumandan', 8)).toBeNull();
        expect(type(createScanBuffer(), 'DGS-26-0041', 8)).toBeNull();
    });

    it('starts over after a pause, so keys typed before the scan do not spoil it', () => {
        const buffer = createScanBuffer();
        buffer.push('2', 0);
        buffer.push('0', 200);

        expect(type(buffer, 'DGS-26-004127', 8, 'Enter', 1000)).toBe('DGS-26-004127');
    });
});
