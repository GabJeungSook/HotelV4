<?php

declare(strict_types=1);

namespace App\Http\Controllers;

use App\Models\User;
use App\Queries\DueOutQuery;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * The desk alerts feed (JSON): the branch's in-house rooms and when each is due out. Polled by
 * every front desk page; the chime and the toast are worked out in the browser on its own clock.
 */
final class DeskAlertController extends Controller
{
    public function index(Request $request, DueOutQuery $dueOut): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        return response()->json([...$dueOut->forBranch((int) $user->branch_id), 'poll' => (int) config('hotel.polling.desk_alerts', 30)]);
    }
}
