/**
 * Roomboy ↔ front desk chat (Gab, 2026-12-02): typed calls to the JSON routes in routes/chat.php,
 * shared by the desk panel (ChatButton) and the web phone page (Housekeeping/Chat).
 */
export interface ChatMessage {
    id: number;
    thread: string;
    quick: string | null;
    body: string | null;
    text: string;
    room: string | null;
    by: string;
    by_desk: boolean;
    mine: boolean;
    at: string;
}

export interface ChatThread {
    key: string;
    title: string;
    subtitle: string;
    unread: number;
    last: ChatMessage | null;
}

export interface ChatThreads {
    threads: ChatThread[];
    quick: { key: string; label: string }[];
    rooms: { id: number; number: string }[];
    poll: number;
}

export interface ChatSummary {
    unread: number;
    latest: (ChatMessage & { thread_title: string }) | null;
}

function xsrf(): string {
    const match = document.cookie.match(/(?:^|;\s*)XSRF-TOKEN=([^;]+)/);

    return match ? decodeURIComponent(match[1]) : '';
}

async function call<T>(url: string, body?: Record<string, unknown>): Promise<T> {
    const response = await fetch(url, {
        method: body ? 'POST' : 'GET',
        credentials: 'same-origin',
        cache: 'no-store',
        headers: {
            Accept: 'application/json',
            'X-Requested-With': 'XMLHttpRequest',
            ...(body ? { 'Content-Type': 'application/json', 'X-XSRF-TOKEN': xsrf() } : {}),
        },
        body: body ? JSON.stringify(body) : undefined,
    });
    const data = (await response.json().catch(() => ({}))) as T & { message?: string };

    if (!response.ok) {
        throw new Error(data.message ?? 'The message could not be sent. Check the connection and try again.');
    }

    return data;
}

export const chatApi = {
    summary: () => call<ChatSummary>(route('chat.summary')),
    threads: () => call<ChatThreads>(route('chat.threads')),
    messages: (thread: string, after?: number) => call<{ messages: ChatMessage[] }>(route('chat.messages', { thread, ...(after ? { after } : {}) })),
    send: (thread: string, payload: { quick?: string | null; body?: string | null; room_id?: number | null }) =>
        call<{ messages: ChatMessage[] }>(route('chat.send', thread), payload),
    read: (thread: string, upTo: number) => call<ChatSummary>(route('chat.read', thread), { up_to: upTo }),
};

/** A short two-note chime from Web Audio, so no sound file is shipped. Silent if blocked. */
export function chime(): void {
    try {
        const Ctx = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;

        if (!Ctx) {
            return;
        }

        const ctx = new Ctx();
        [880, 1320].forEach((freq, i) => {
            const osc = ctx.createOscillator();
            const gain = ctx.createGain();
            const start = ctx.currentTime + i * 0.14;
            osc.frequency.value = freq;
            gain.gain.setValueAtTime(0.0001, start);
            gain.gain.exponentialRampToValueAtTime(0.18, start + 0.02);
            gain.gain.exponentialRampToValueAtTime(0.0001, start + 0.22);
            osc.connect(gain).connect(ctx.destination);
            osc.start(start);
            osc.stop(start + 0.25);
        });
        setTimeout(() => void ctx.close(), 800);
    } catch {
        // No sound is fine; the toast and the badge still show.
    }
}
