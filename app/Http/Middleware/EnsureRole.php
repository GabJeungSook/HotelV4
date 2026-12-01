<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Enums\BranchStatus;
use App\Enums\Role;
use App\Models\Branch;
use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * `role:frontdesk,supervisor` on a route group (TRD §4.1). Any other role gets HTTP 403, which
 * renders the no-permission page (51). Policies then guard the record itself.
 */
final class EnsureRole
{
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (! $user instanceof User || ! in_array($user->role->value, $roles, true) || ! $user->is_active) {
            abort(403);
        }

        // An inactive branch is fully stopped (Gab, 2026-12-01): its staff signed in before the
        // switch are stopped on their next request. The owner has no branch and reads on.
        if ($user->branch_id !== null && Branch::query()->withoutGlobalScopes()->whereKey($user->branch_id)->value('status') === BranchStatus::Inactive) {
            abort(403, 'This branch is switched off.');
        }

        return $next($request);
    }

    public static function using(Role ...$roles): string
    {
        return 'role:'.implode(',', array_map(static fn (Role $r): string => $r->value, $roles));
    }
}
