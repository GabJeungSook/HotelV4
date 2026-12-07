import { ref } from 'vue';

/**
 * The desk's sounds, made with Web Audio so no sound file is shipped (Gab, 2026-12-07): the chat
 * chime, a soft single note when a room is due out soon, and a firmer three-note chime when a room
 * becomes overdue. One switch per computer turns them all off (user menu → Sound alerts); it is a
 * convenience kept in this browser, never sent to the server. Silent if the browser blocks audio
 * (until the first click on the page) or has no Web Audio.
 */
export type ChimeKind = 'chat' | 'due_soon' | 'overdue';

const KEY = 'homi.sound';

function readEnabled(): boolean {
    try {
        return window.localStorage.getItem(KEY) !== 'off';
    } catch {
        return true;
    }
}

/** Whether sounds play on this computer. */
export const soundOn = ref(typeof window === 'undefined' ? true : readEnabled());

export function setSound(on: boolean): void {
    soundOn.value = on;

    try {
        window.localStorage.setItem(KEY, on ? 'on' : 'off');
    } catch {
        // Not remembered (private window); it still applies until the page reloads.
    }
}

// [frequency Hz, start offset s, length s] per note, and the peak volume.
const tones: Record<ChimeKind, { notes: [number, number, number][]; peak: number; wave: OscillatorType }> = {
    chat: { notes: [[880, 0, 0.22], [1320, 0.14, 0.22]], peak: 0.18, wave: 'sine' },
    due_soon: { notes: [[740, 0, 0.45]], peak: 0.14, wave: 'sine' },
    overdue: { notes: [[988, 0, 0.2], [784, 0.18, 0.2], [988, 0.36, 0.38]], peak: 0.24, wave: 'triangle' },
};

export function chime(kind: ChimeKind = 'chat'): void {
    if (!soundOn.value) {
        return;
    }

    try {
        const Ctx = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;

        if (!Ctx) {
            return;
        }

        const ctx = new Ctx();
        const tone = tones[kind];
        let end = 0;

        tone.notes.forEach(([freq, at, length]) => {
            const osc = ctx.createOscillator();
            const gain = ctx.createGain();
            const start = ctx.currentTime + at;
            osc.type = tone.wave;
            osc.frequency.value = freq;
            gain.gain.setValueAtTime(0.0001, start);
            gain.gain.exponentialRampToValueAtTime(tone.peak, start + 0.02);
            gain.gain.exponentialRampToValueAtTime(0.0001, start + length);
            osc.connect(gain).connect(ctx.destination);
            osc.start(start);
            osc.stop(start + length + 0.03);
            end = Math.max(end, at + length);
        });
        setTimeout(() => void ctx.close(), (end + 0.5) * 1000);
    } catch {
        // No sound is fine; the toast still shows.
    }
}
