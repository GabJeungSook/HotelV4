<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Models\User;
use App\Services\HoldExpiry;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Expires the branch's kiosk holds that ran out before a live screen reads them (the board,
 * Today and the kiosk, web and API). The every-minute ExpireKioskHolds job stays the main
 * path; this keeps those screens honest when the scheduler is late or not running, so a lapsed
 * hold never shows as "Hold 0:00" or keeps its room off sale. Reads only: the actions that
 * take a room already expire due holds inside their own transaction. One indexed UPDATE that
 * normally touches no row.
 */
final class ExpireDueHolds
{
    public function __construct(private readonly HoldExpiry $holds) {}

    public function handle(Request $request, Closure $next): Response
    {
        $user = $request->user();

        if ($request->isMethodSafe() && $user instanceof User && $user->branch_id !== null) {
            $this->holds->expireDue((int) $user->branch_id);
        }

        return $next($request);
    }
}
