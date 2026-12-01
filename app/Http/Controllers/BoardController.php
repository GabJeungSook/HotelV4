<?php

declare(strict_types=1);

namespace App\Http\Controllers;

use App\Enums\StaySource;
use App\Enums\StayState;
use App\Models\Branch;
use App\Models\Stay;
use App\Models\User;
use App\Queries\BoardQuery;
use App\Queries\HoldScreenQuery;
use App\Queries\KioskOrderQuery;
use App\Queries\KioskScreenQuery;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response;

/**
 * The room board (4, 4b, 4c): BoardQuery, refreshed every 15 s by a partial reload of `board`;
 * the kiosk holds sheet (5) reloads `holds` every 5 s while it is open. A hold code typed into
 * the search, or scanned with a USB scanner on any front desk screen (`scan`), opens the confirm
 * screen (7).
 */
final class BoardController extends Controller
{
    public function index(Request $request, BoardQuery $board, HoldScreenQuery $holds, KioskOrderQuery $kioskOrder, KioskScreenQuery $kiosk): Response|RedirectResponse
    {
        /** @var User $user */
        $user = $request->user();
        $branchId = (int) $user->branch_id;
        $q = mb_substr(trim($request->string('q')->toString()), 0, 40);
        $floor = $request->string('floor')->toString();

        if (self::isCode($q)) {
            $hold = Stay::query()->where('code', mb_strtoupper($q))->where('state', StayState::Held)->first();

            if ($hold !== null) {
                return redirect()->route('stays.confirm', $hold);
            }
        }

        $checkoutEnabled = (bool) Branch::query()->whereKey($branchId)->value('kiosk_checkout_enabled');

        return Inertia::render('Board/Index', [
            'board' => Inertia::defer(fn (): array => $board->forBranch($branchId, $q, $floor)),
            'holds' => fn (): array => $holds->holds($branchId),
            'checkoutEnabled' => $checkoutEnabled,
            'checkoutRequests' => fn (): array => $checkoutEnabled ? $kiosk->checkoutRequests($branchId) : [],
            'kioskOrder' => Inertia::defer(fn (): array => $kioskOrder->forBranch($branchId)),
            'filters' => ['q' => $q, 'floor' => $floor],
            'poll' => config('hotel.polling.board'),
            'holdsPoll' => config('hotel.polling.kiosk_holds'),
        ]);
    }

    /**
     * The guest's QR (30) read by a USB scanner on any front desk screen (useHoldScanner). A kiosk
     * booking not yet checked in opens its confirm screen (7), which also says when the hold ran
     * out; a stay already checked in opens its folio. Anything else goes back with a toast.
     */
    public function scan(Request $request): RedirectResponse
    {
        $code = mb_strtoupper(mb_substr(trim($request->string('code')->toString()), 0, 40));
        $stay = self::isCode($code) ? Stay::query()->where('code', $code)->first() : null;

        if ($stay !== null && in_array($stay->state, [StayState::CheckedIn, StayState::CheckedOut], true)) {
            Inertia::flash('toast', ['type' => 'info', 'message' => "{$code} is already checked in."]);

            return redirect()->route('stays.show', $stay);
        }

        if ($stay !== null && $stay->source === StaySource::Kiosk) {
            return redirect()->route('stays.confirm', $stay);
        }

        Inertia::flash('toast', ['type' => 'error', 'title' => 'No kiosk booking found', 'message' => $code === ''
            ? 'The scan came through empty. Scan the QR again, or type the code under it in the board search.'
            : "No kiosk booking here has the code {$code}. Check the code under the QR, or scan it again."]);

        return redirect()->back(fallback: route('board'));
    }

    /** A stay code as the kiosk prints it under the QR: DGS-26-004127. */
    private static function isCode(string $value): bool
    {
        return preg_match('/^[A-Z0-9]{2,6}-\d{2}-\d{6}$/i', $value) === 1;
    }
}
