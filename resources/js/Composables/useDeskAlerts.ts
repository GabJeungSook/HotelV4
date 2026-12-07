/**
 * Desk alerts (Gab, 2026-12-07): on every front desk page, a soft tone and a toast when a room is
 * due out in 15 minutes, and a chime and a toast that stays until closed the moment it is overdue.
 * The server only lists the in-house rooms and their due-out times (DeskAlertController, polled);
 * the timing runs here on the browser clock, corrected by the server's own `now`.
 *
 * Each alert fires once per computer per stay and due-out time: an extension moves the time and
 * so arms the alerts again. Alerts that were already due when the page first loaded are marked
 * without noise; a single quiet toast then says how many rooms are overdue.
 */
export interface DueStay {
    id: number;
    room: string;
    guest: string;
    due_out_at: string;
}

export interface DeskAlert {
    kind: 'due_soon' | 'overdue';
    stay: DueStay;
    key: string;
}

/** The key one alert is remembered under: the stay, the kind and the due-out time it was for. */
export const alertKey = (kind: DeskAlert['kind'], stay: DueStay): string => `${stay.id}:${kind}:${stay.due_out_at}`;

/**
 * The alerts due at `nowMs` that have not fired yet. A room already overdue only gets the overdue
 * alert, never a late "due soon" as well.
 */
export function dueAlerts(stays: DueStay[], nowMs: number, warnMinutes: number, fired: ReadonlySet<string>): DeskAlert[] {
    const out: DeskAlert[] = [];

    for (const stay of stays) {
        const due = Date.parse(stay.due_out_at);

        if (Number.isNaN(due)) {
            continue;
        }

        if (nowMs >= due) {
            const key = alertKey('overdue', stay);

            if (!fired.has(key)) {
                out.push({ kind: 'overdue', stay, key });
            }
        } else if (nowMs >= due - warnMinutes * 60_000) {
            const key = alertKey('due_soon', stay);

            if (!fired.has(key)) {
                out.push({ kind: 'due_soon', stay, key });
            }
        }
    }

    return out;
}

const STORE = 'homi.deskAlerts';
const KEEP_MS = 2 * 24 * 60 * 60 * 1000;

/** The alerts already shown on this computer (key → when), pruned after two days. */
export function loadFired(nowMs: number): Map<string, number> {
    try {
        const raw = JSON.parse(window.localStorage.getItem(STORE) ?? '{}') as Record<string, number>;

        return new Map(Object.entries(raw).filter(([, at]) => typeof at === 'number' && nowMs - at < KEEP_MS));
    } catch {
        return new Map();
    }
}

export function saveFired(fired: Map<string, number>): void {
    try {
        window.localStorage.setItem(STORE, JSON.stringify(Object.fromEntries(fired)));
    } catch {
        // Not remembered (private window): the alerts still fire once while the page is open.
    }
}
