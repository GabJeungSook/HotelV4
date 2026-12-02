<?php

declare(strict_types=1);

use App\Actions\Chat\SendChatMessage;
use App\Exceptions\ActionRefused;
use App\Models\Branch;
use App\Models\ChatMessage;
use Database\Seeders\DatabaseSeeder;
use Laravel\Sanctum\Sanctum;
use Tests\Support\Hotel;

/*
| Roomboy ↔ front desk chat (Gab, 2026-12-02): a group thread for the branch and one private
| thread per housekeeper. Dodong cleans floors 1–2, Joy 2–3; Jessa is front desk.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-12-02 01:00:00'); // 9:00 AM Manila
    $this->dodong = Hotel::user('dodong.lumayag');
    $this->joy = Hotel::user('joy.pacana');
    $this->desk = Hotel::user('jessa.delacruz');
    $this->send = fn ($by, string $thread, ?string $quick, ?string $body = null, ?int $room = null) => app(SendChatMessage::class)->handle($by, $thread, $quick, $body, $room);
});

it('lets a roomboy send a quick reply about a room to the front desk, who sees it unread', function (): void {
    $thread = "hk-{$this->dodong->id}";

    $this->actingAs($this->dodong)
        ->postJson("/chat/threads/{$thread}", ['quick' => 'towels', 'body' => 'Two sets please', 'room_id' => Hotel::room('205')->id])
        ->assertCreated()
        ->assertJsonPath('messages.0.text', 'Need towels or linens · Two sets please')
        ->assertJsonPath('messages.0.room', '205')
        ->assertJsonPath('messages.0.mine', true);

    $this->actingAs($this->desk)->getJson('/chat/summary')
        ->assertJsonPath('unread', 1)
        ->assertJsonPath('latest.by', 'Dodong Lumayag')
        ->assertJsonPath('latest.thread_title', 'Dodong Lumayag');

    $threads = $this->actingAs($this->desk)->getJson('/chat/threads')->assertOk()->json('threads');
    expect(array_column($threads, 'title'))->toBe(['Everyone', 'Dodong Lumayag', 'Joy Pacaña']) // Nonoy is inactive
        ->and($threads[1]['unread'])->toBe(1)
        ->and($threads[1]['subtitle'])->toBe('Floors 1–2');

    // Opening it marks it read.
    $last = ChatMessage::query()->max('id');
    $this->actingAs($this->desk)->postJson("/chat/threads/{$thread}/read", ['up_to' => $last])->assertJsonPath('unread', 0);
});

it('keeps a roomboy out of another roomboy\'s thread, and shows the group to everyone', function (): void {
    ($this->send)($this->desk, "hk-{$this->joy->id}", null, 'Joy, please do 301 first.');
    ($this->send)($this->desk, 'group', 'thanks');

    $this->actingAs($this->dodong)->getJson("/chat/threads/hk-{$this->joy->id}")->assertNotFound();
    $this->actingAs($this->dodong)->postJson("/chat/threads/hk-{$this->joy->id}", ['body' => 'hi'])->assertNotFound();

    $this->actingAs($this->dodong)->getJson('/chat/summary')->assertJsonPath('unread', 1)->assertJsonPath('latest.text', 'Thank you');
    $this->actingAs($this->joy)->getJson('/chat/summary')->assertJsonPath('unread', 2);
    $this->actingAs($this->joy)->getJson('/chat/threads')->assertJsonPath('threads.0.title', 'Front desk')
        ->assertJsonPath('threads.0.last.text', 'Joy, please do 301 first.')
        ->assertJsonPath('threads.0.last.by_desk', true);
});

it('refuses an empty message, a desk quick reply from a roomboy, and a room of another branch', function (): void {
    $thread = "hk-{$this->dodong->id}";

    $this->actingAs($this->dodong)->postJson("/chat/threads/{$thread}", ['body' => '  '])->assertUnprocessable();
    expect(fn () => ($this->send)($this->dodong, $thread, 'on_it'))->toThrow(ActionRefused::class, 'That quick message is not available.');

    $other = Branch::factory()->create();
    $room = Hotel::room('205')->replicate()->forceFill(['branch_id' => $other->id, 'number' => '999']);
    $room->saveQuietly();
    expect(fn () => ($this->send)($this->dodong, $thread, 'broken', null, $room->id))->toThrow(ActionRefused::class, 'That room is not in this branch.');
});

it('polls only the new messages of a thread', function (): void {
    $first = ($this->send)($this->dodong, 'group', 'supplies');
    ($this->send)($this->desk, 'group', 'on_it');

    $this->actingAs($this->dodong)->getJson("/chat/threads/group?after={$first->id}")
        ->assertJsonCount(1, 'messages')
        ->assertJsonPath('messages.0.text', 'On it')
        ->assertJsonPath('messages.0.mine', false);
});

it('serves the roomboy app the same chat over the API, with their quick replies and rooms', function (): void {
    Sanctum::actingAs($this->dodong);

    $this->getJson('/api/chat/threads')->assertOk()
        ->assertJsonPath('threads.1.key', 'group')
        ->assertJsonPath('quick.0.label', 'Need towels or linens')
        ->assertJsonPath('poll', 5);
    expect(collect($this->getJson('/api/chat/threads')->json('rooms'))->pluck('number'))->toContain('101')->not->toContain('301');

    $this->postJson("/api/chat/threads/hk-{$this->dodong->id}", ['quick' => 'guest_inside', 'room_id' => Hotel::room('103')->id])->assertCreated();
    expect(ChatMessage::query()->sole()->only(['thread', 'quick']))->toBe(['thread' => "hk-{$this->dodong->id}", 'quick' => 'guest_inside']);
});

it('keeps chat off for a branch with housekeeping switched off, and away from other roles', function (): void {
    $this->actingAs(Hotel::user('grace.tolentino'))->getJson('/chat/summary')->assertForbidden();

    Hotel::branch()->update(['housekeeping_enabled' => false]);
    $this->actingAs($this->desk)->getJson('/chat/summary')->assertStatus(403);
});

it('opens the chat page on the roomboy\'s phone', function (): void {
    $this->actingAs($this->dodong)->get('/housekeeping/chat')->assertOk()
        ->assertInertia(fn ($page) => $page->component('Housekeeping/Chat')->where('poll', 5));
});
