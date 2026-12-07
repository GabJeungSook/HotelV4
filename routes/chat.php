<?php

declare(strict_types=1);

use App\Http\Controllers\ChatController;
use Illuminate\Support\Facades\Route;

// Roomboy ↔ front desk chat (Gab, 2026-12-02), JSON for the desk panel and the web phone page.
// Threads: `group` and `hk-{housekeeper id}`; ChatQuery::canUse decides who sees which.
Route::middleware(['auth', 'role:frontdesk,supervisor,housekeeper', 'module:housekeeping_enabled'])->prefix('chat')->group(function (): void {
    Route::get('/summary', [ChatController::class, 'summary'])->name('chat.summary');
    Route::get('/threads', [ChatController::class, 'threads'])->name('chat.threads');
    Route::get('/threads/{thread}', [ChatController::class, 'messages'])->where('thread', 'group|hk-\d+')->name('chat.messages');
    Route::post('/threads/{thread}', [ChatController::class, 'send'])->where('thread', 'group|hk-\d+')->name('chat.send');
    Route::post('/threads/{thread}/read', [ChatController::class, 'read'])->where('thread', 'group|hk-\d+')->name('chat.read');
    // The desk sets a roomboy off duty who forgot to (Gab, 2026-12-07).
    Route::post('/threads/{thread}/off-duty', [ChatController::class, 'offDuty'])->where('thread', 'hk-\d+')->middleware('role:frontdesk,supervisor')->name('chat.off-duty');
});
