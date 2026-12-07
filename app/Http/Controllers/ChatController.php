<?php

declare(strict_types=1);

namespace App\Http\Controllers;

use App\Actions\Chat\MarkChatRead;
use App\Actions\Chat\SendChatMessage;
use App\Actions\Housekeeping\GoOffDuty;
use App\Enums\DutyEndReason;
use App\Enums\Role;
use App\Exceptions\ActionRefused;
use App\Http\Requests\SendChatMessageRequest;
use App\Models\User;
use App\Queries\ChatQuery;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Roomboy ↔ front desk chat (Gab, 2026-12-02), JSON only: the front desk panel and the web phone
 * page call it with fetch, the native app through /api with a Sanctum token. Polled every
 * `hotel.chat.poll_seconds`.
 */
final class ChatController extends Controller
{
    public function __construct(private readonly ChatQuery $chat) {}

    /** The badge and the toast: unread total and the newest unread message. */
    public function summary(Request $request): JsonResponse
    {
        return response()->json($this->chat->summary($this->user($request)));
    }

    /** The thread list, with what this user can send. */
    public function threads(Request $request): JsonResponse
    {
        $user = $this->user($request);

        return response()->json([
            'threads' => $this->chat->threads($user),
            ...$this->chat->compose($user),
            'poll' => (int) config('hotel.chat.poll_seconds', 5),
        ]);
    }

    /**
     * "Set off duty" from a roomboy's thread (Gab, 2026-12-07): the front desk or a supervisor ends
     * the duty of a roomboy who forgot to. Returns the threads with the new status.
     */
    public function offDuty(Request $request, string $thread, GoOffDuty $offDuty): JsonResponse
    {
        $user = $this->user($request);
        $id = ChatQuery::housekeeperOf($thread);
        $roomboy = $id === null ? null : User::query()->where('role', Role::Housekeeper)->find($id);

        if ($roomboy === null || ! $this->chat->canUse($user, $thread)) {
            throw ActionRefused::because('This roomboy could not be found.');
        }

        $offDuty->handle($user, $roomboy, DutyEndReason::Desk);

        return response()->json(['message' => "{$roomboy->name} is off duty.", 'threads' => $this->chat->threads($user)]);
    }

    /** One thread: the last 60 messages, or those after ?after= (polling). */
    public function messages(Request $request, string $thread): JsonResponse
    {
        $user = $this->user($request);
        abort_unless($this->chat->canUse($user, $thread), 404);
        $after = $request->filled('after') ? $request->integer('after') : null;

        return response()->json(['messages' => $this->chat->messages($user, $thread, $after)]);
    }

    public function send(SendChatMessageRequest $request, string $thread, SendChatMessage $send): JsonResponse
    {
        $user = $this->user($request);
        abort_unless($this->chat->canUse($user, $thread), 404);
        $message = $send->handle(
            $user,
            $thread,
            $request->filled('quick') ? $request->string('quick')->toString() : null,
            $request->filled('body') ? $request->string('body')->toString() : null,
            $request->filled('room_id') ? $request->integer('room_id') : null,
        );

        return response()->json(['messages' => $this->chat->messages($user, $thread, $message->id - 1)], 201);
    }

    public function read(Request $request, string $thread, MarkChatRead $read): JsonResponse
    {
        $user = $this->user($request);
        abort_unless($this->chat->canUse($user, $thread), 404);
        $read->handle($user, $thread, $request->integer('up_to'));

        return response()->json($this->chat->summary($user));
    }

    private function user(Request $request): User
    {
        /** @var User $user */
        $user = $request->user();

        return $user;
    }
}
