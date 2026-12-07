<?php

declare(strict_types=1);

namespace App\Queries;

use App\Enums\Role;
use App\Models\ChatMessage;
use App\Models\ChatRead;
use App\Models\Room;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

/**
 * Roomboy ↔ front desk chat (Gab, 2026-12-02). Threads of a branch: `group` (every housekeeper
 * and the front desk) and `hk-{id}` (one housekeeper and the front desk). A housekeeper sees the
 * group and their own thread; the front desk and supervisors see every thread of their branch.
 * Unread = messages from someone else after the reader's chat_reads.last_read_id.
 */
final class ChatQuery
{
    public const GROUP = 'group';

    public function __construct(
        private readonly CleaningQuery $cleaning,
        private readonly DutyQuery $duty,
    ) {}

    public static function direct(int $housekeeperId): string
    {
        return "hk-{$housekeeperId}";
    }

    /** The housekeeper id of a direct thread (`hk-12` → 12), or null for the group thread. */
    public static function housekeeperOf(string $thread): ?int
    {
        return preg_match('/^hk-(\d+)$/', $thread, $m) === 1 ? (int) $m[1] : null;
    }

    public static function isDesk(User $user): bool
    {
        return in_array($user->role, [Role::Frontdesk, Role::Supervisor], true);
    }

    /** Whether the user may read and write in this thread. */
    public function canUse(User $user, string $thread): bool
    {
        if ($user->branch_id === null || ! $user->is_active) {
            return false;
        }

        if ($user->role === Role::Housekeeper) {
            return $thread === self::GROUP || $thread === self::direct($user->id);
        }

        if (! self::isDesk($user)) {
            return false;
        }

        if ($thread === self::GROUP) {
            return true;
        }

        return preg_match('/^hk-(\d+)$/', $thread, $m) === 1
            && User::query()->whereKey((int) $m[1])->where('role', Role::Housekeeper)->where('branch_id', $user->branch_id)->exists();
    }

    /**
     * The thread list: for a housekeeper "Front desk" (their own) then "Everyone"; for the desk
     * "Everyone" then one thread per active housekeeper, the latest conversation first.
     *
     * @return list<array{key: string, title: string, subtitle: string, unread: int, last: array<string, mixed>|null, presence?: array<string, mixed>|null}>
     */
    public function threads(User $user): array
    {
        if ($user->role === Role::Housekeeper) {
            $threads = [
                ['key' => self::direct($user->id), 'title' => 'Front desk', 'subtitle' => 'Just you and the front desk'],
                ['key' => self::GROUP, 'title' => 'Everyone', 'subtitle' => 'All housekeepers and the front desk'],
            ];
        } else {
            $threads = [['key' => self::GROUP, 'title' => 'Everyone', 'subtitle' => 'All housekeepers and the front desk']];
            $housekeepers = User::query()->where('branch_id', $user->branch_id)
                ->where('role', Role::Housekeeper)->where('is_active', true)->orderBy('name')->get();

            // Each roomboy's status for the desk (Gab, 2026-12-07): online, on duty but unreachable, or off duty.
            $presence = $this->duty->presence($housekeepers);

            foreach ($housekeepers as $h) {
                $threads[] = ['key' => self::direct($h->id), 'title' => $h->name, 'subtitle' => $this->cleaning->floorsLabel($h), 'presence' => $presence[$h->id] ?? null];
            }
        }

        $keys = array_column($threads, 'key');
        $unread = $this->unreadByThread($user, $keys);
        $lastIds = ChatMessage::query()->whereIn('thread', $keys)->groupBy('thread')->selectRaw('thread, MAX(id) AS id')->pluck('id', 'thread');
        $last = ChatMessage::query()->with(['sender', 'room'])->whereIn('id', $lastIds->values())->get()->keyBy('thread');

        $rows = array_map(fn (array $t): array => [
            ...$t,
            'unread' => $unread[$t['key']] ?? 0,
            'last' => isset($last[$t['key']]) ? $this->row($user, $last[$t['key']]) : null,
        ], $threads);

        if (self::isDesk($user)) {
            // "Everyone" stays on top; the roomboys follow by their latest message.
            $group = array_shift($rows);
            usort($rows, fn (array $a, array $b): int => ($b['last']['id'] ?? 0) <=> ($a['last']['id'] ?? 0));
            array_unshift($rows, $group);
        }

        return $rows;
    }

    /**
     * What the desk's top bar and the phone's tab badge poll every few seconds: the unread total
     * and the newest unread message (for the toast), nothing more.
     *
     * @return array{unread: int, latest: array<string, mixed>|null}
     */
    public function summary(User $user): array
    {
        $keys = $this->keys($user);
        $unread = $this->unreadByThread($user, $keys);
        $latest = null;

        if (array_sum($unread) > 0) {
            $message = $this->unreadQuery($user, $keys)->with(['sender', 'room'])->orderByDesc('id')->first();
            $latest = $message === null ? null : [...$this->row($user, $message), 'thread_title' => $this->title($user, $message->thread)];
        }

        return ['unread' => array_sum($unread), 'latest' => $latest];
    }

    /**
     * A thread's messages, oldest first: the last 60, or only those after `$after` (polling).
     *
     * @return list<array<string, mixed>>
     */
    public function messages(User $user, string $thread, ?int $after = null): array
    {
        $query = ChatMessage::query()->with(['sender', 'room'])->where('thread', $thread);

        $messages = $after !== null
            ? $query->where('id', '>', $after)->orderBy('id')->limit(200)->get()
            : $query->orderByDesc('id')->limit(60)->get()->reverse()->values();

        return array_values($messages->map(fn (ChatMessage $m): array => $this->row($user, $m))->all());
    }

    /**
     * The quick replies this user can send, and for a housekeeper the rooms they can tag.
     *
     * @return array{quick: list<array{key: string, label: string}>, rooms: list<array{id: int, number: string}>}
     */
    public function compose(User $user): array
    {
        $quick = (array) config($user->role === Role::Housekeeper ? 'hotel.chat.quick' : 'hotel.chat.desk_quick', []);
        $rooms = $user->role === Role::Housekeeper
            ? Room::query()->whereIn('floor_id', $user->floors()->pluck('floors.id'))->orderBy('number')->get(['id', 'number'])
                ->map(fn (Room $r): array => ['id' => $r->id, 'number' => (string) $r->number])->values()->all()
            : [];

        return [
            'quick' => array_map(fn (string $k, string $label): array => ['key' => $k, 'label' => $label], array_keys($quick), $quick),
            'rooms' => $rooms,
        ];
    }

    /** @return list<string> */
    public function keys(User $user): array
    {
        return array_column($this->threadKeys($user), 'key');
    }

    /** @return list<array{key: string}> */
    private function threadKeys(User $user): array
    {
        if ($user->role === Role::Housekeeper) {
            return [['key' => self::direct($user->id)], ['key' => self::GROUP]];
        }

        $ids = User::query()->where('branch_id', $user->branch_id)->where('role', Role::Housekeeper)->pluck('id');

        return [['key' => self::GROUP], ...$ids->map(fn ($id): array => ['key' => self::direct((int) $id)])->all()];
    }

    /**
     * @param  list<string>  $keys
     * @return array<string, int>
     */
    private function unreadByThread(User $user, array $keys): array
    {
        return $this->unreadQuery($user, $keys)->groupBy('thread')->selectRaw('thread, COUNT(*) AS n')
            ->pluck('n', 'thread')->map(fn ($n): int => (int) $n)->all();
    }

    /**
     * @param  list<string>  $keys
     * @return Builder<ChatMessage>
     */
    private function unreadQuery(User $user, array $keys): Builder
    {
        return ChatMessage::query()->whereIn('thread', $keys)->where('sender_id', '!=', $user->id)
            ->where('id', '>', DB::raw('COALESCE((SELECT r.last_read_id FROM chat_reads r WHERE r.user_id = '.(int) $user->id.' AND r.thread = chat_messages.thread), 0)'));
    }

    private function title(User $user, string $thread): string
    {
        if ($thread === self::GROUP) {
            return 'Everyone';
        }

        if ($user->role === Role::Housekeeper) {
            return 'Front desk';
        }

        return (string) User::query()->whereKey((int) substr($thread, 3))->value('name');
    }

    /** @return array<string, mixed> */
    private function row(User $user, ChatMessage $m): array
    {
        $quick = $m->quick === null ? null : (config('hotel.chat.quick.'.$m->quick) ?? config('hotel.chat.desk_quick.'.$m->quick) ?? $m->quick);
        $desk = $m->sender !== null && self::isDesk($m->sender);

        return [
            'id' => $m->id,
            'thread' => $m->thread,
            'quick' => $quick,
            'body' => $m->body,
            'text' => trim(implode(' · ', array_filter([$quick, $m->body]))),
            'room' => $m->room?->number === null ? null : (string) $m->room->number,
            'by' => $m->sender->name ?? '',
            'by_desk' => $desk,
            'mine' => $m->sender_id === $user->id,
            'at' => $m->created_at->toIso8601String(),
        ];
    }

    /** The newest message id of a thread, 0 when empty. */
    public function lastId(string $thread): int
    {
        return (int) ChatMessage::query()->where('thread', $thread)->max('id');
    }

    /** The user's read mark on a thread. */
    public function readId(User $user, string $thread): int
    {
        return (int) ChatRead::query()->where('user_id', $user->id)->where('thread', $thread)->value('last_read_id');
    }
}
