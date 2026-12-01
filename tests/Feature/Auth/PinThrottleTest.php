<?php

declare(strict_types=1);

use App\Http\Middleware\EnsureDeviceKey;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Support\Str;
use Tests\Support\Hotel;

/*
| Rate limits on the PIN screens (QA 2026-12-01). The unlock form checks a supervisor's or
| admin's password and the switch-user form a member's PIN; neither counted wrong tries against
| the person, so a signed-in clerk could guess without limit. Both are now throttled.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00');
    Hotel::openShift();
    $this->actingAs(Hotel::frontdesk())->withUnencryptedCookie(EnsureDeviceKey::COOKIE, (string) Str::uuid());
});

it('stops guessing a supervisor password on the unlock form after five tries a minute', function (): void {
    foreach (range(1, 5) as $_) {
        $this->post('/pin/unlock', ['username' => 'carol.villanueva', 'password' => 'guess'])->assertStatus(302);
    }

    $this->post('/pin/unlock', ['username' => 'carol.villanueva', 'password' => 'guess'])->assertStatus(429);
});

it('stops guessing PINs on switch-user after ten tries a minute', function (): void {
    foreach (range(1, 10) as $_) {
        $this->post('/switch-user', ['user_id' => Hotel::user('mark.sumagaysay')->id, 'pin' => '0000'])->assertStatus(302);
    }

    $this->post('/switch-user', ['user_id' => Hotel::user('mark.sumagaysay')->id, 'pin' => '0000'])->assertStatus(429);
});
