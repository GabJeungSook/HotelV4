import { alertKey, dueAlerts, type DueStay } from '../useDeskAlerts';

const stay = (id: number, due: string): DueStay => ({ id, room: String(100 + id), guest: `Guest ${id}`, due_out_at: due });
const at = (iso: string): number => Date.parse(iso);

describe('dueAlerts', () => {
    const stays = [stay(1, '2026-12-07T06:30:00Z'), stay(2, '2026-12-07T07:00:00Z')];

    it('says nothing while a room has more than the warning time left', () => {
        expect(dueAlerts(stays, at('2026-12-07T06:14:00Z'), 15, new Set())).toEqual([]);
    });

    it('warns once when a room is 15 minutes from due out', () => {
        const alerts = dueAlerts(stays, at('2026-12-07T06:15:00Z'), 15, new Set());

        expect(alerts.map((a) => [a.kind, a.stay.id])).toEqual([['due_soon', 1]]);
        expect(dueAlerts(stays, at('2026-12-07T06:20:00Z'), 15, new Set([alerts[0].key]))).toEqual([]);
    });

    it('chimes overdue the moment the due-out time passes, and only once', () => {
        const fired = new Set([alertKey('due_soon', stays[0])]);
        const alerts = dueAlerts(stays, at('2026-12-07T06:30:00Z'), 15, fired);

        expect(alerts.map((a) => [a.kind, a.stay.id])).toEqual([['overdue', 1]]);
        fired.add(alerts[0].key);
        expect(dueAlerts(stays, at('2026-12-07T06:31:00Z'), 15, fired)).toEqual([]);
    });

    it('gives a room already over only the overdue alert, not a late warning too', () => {
        const alerts = dueAlerts(stays, at('2026-12-07T07:05:00Z'), 15, new Set());

        expect(alerts.map((a) => [a.kind, a.stay.id])).toEqual([
            ['overdue', 1],
            ['overdue', 2],
        ]);
    });

    it('arms the alerts again when a stay is extended to a new due-out time', () => {
        const fired = new Set([alertKey('overdue', stays[0])]);
        const extended = [stay(1, '2026-12-07T09:30:00Z')];

        expect(dueAlerts(extended, at('2026-12-07T09:30:00Z'), 15, fired).map((a) => a.kind)).toEqual(['overdue']);
    });
});
