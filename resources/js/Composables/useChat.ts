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

/** A roomboy's status for the desk (Gab, 2026-12-07): on duty and connected, on duty but not heard from lately, or off duty. */
export interface ChatPresence {
    state: 'online' | 'unreachable' | 'off';
    on_duty_since: string | null;
    last_seen_at: string | null;
}

export interface ChatThread {
    key: string;
    title: string;
    subtitle: string;
    unread: number;
    last: ChatMessage | null;
    presence?: ChatPresence | null;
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
    offDuty: (thread: string) => call<{ message: string; threads: ChatThread[] }>(route('chat.off-duty', thread), {}),
};

/** The chat chime now lives with the desk's other sounds (and their mute switch) in useChime. */
export { chime } from './useChime';
