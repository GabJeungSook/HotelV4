<?php

declare(strict_types=1);

namespace App\Queries;

use App\Enums\ApprovalAction;
use App\Enums\LineKind;
use App\Enums\StayState;
use App\Models\Approval;
use App\Models\Branch;
use App\Models\FolioLine;
use App\Models\ShiftSession;
use App\Models\Stay;
use App\Services\ReportService;
use Illuminate\Database\Eloquent\Builder;

/**
 * "Shift so far" for the front desk (Gab, 2026-12-02): what a supervisor may ask at any moment —
 * guests in house, checked in, checked out, extended, transferred and cancelled this shift, and
 * what each guest availed. It never carries expected cash, payments or anything collected
 * (the blind count, golden rule 9). Peso sales appear only where the admin turned on
 * `branches.desk_sees_sales`; even then it is what was charged, not what is in the drawer.
 */
final class ShiftSoFarQuery
{
    public function __construct(private readonly ReportService $reports) {}

    /** @return array<string, mixed> */
    public function for(ShiftSession $shift, Branch $branch): array
    {
        $showSales = (bool) $branch->desk_sees_sales;
        $since = $shift->opened_at;

        $extended = FolioLine::query()->where('shift_session_id', $shift->id)->where('kind', LineKind::Extension)
            ->whereNull('reversal_of_id')->whereDoesntHave('reversal');
        $approvals = fn (ApprovalAction $action): int => Approval::query()->where('action', $action)->where('created_at', '>=', $since)->count();

        $counts = [
            'in_house' => Stay::query()->where('state', StayState::CheckedIn)->count(),
            'checked_in' => Stay::query()->where('checkin_shift_id', $shift->id)->count(),
            'checked_out' => Stay::query()->where('checkout_shift_id', $shift->id)->count(),
            'extended' => (clone $extended)->distinct()->count('stay_id'),
            'extensions' => (clone $extended)->count(),
            'transferred' => $approvals(ApprovalAction::Transfer),
            'cancelled' => $approvals(ApprovalAction::CancelStay),
        ];

        // Guests this shift touched: in house now, checked in or out, or charged anything.
        $stays = Stay::query()->with(['room', 'folioLines' => fn ($q) => $q->orderBy('id')])
            ->where(fn (Builder $q) => $q->where('state', StayState::CheckedIn)
                ->orWhere('checkin_shift_id', $shift->id)
                ->orWhere('checkout_shift_id', $shift->id)
                ->orWhereHas('folioLines', fn (Builder $l) => $l->where('shift_session_id', $shift->id)))
            ->whereIn('state', [StayState::CheckedIn, StayState::CheckedOut, StayState::Cancelled])
            ->orderByDesc('checked_in_at')->orderByDesc('id')
            ->get();

        $guests = $stays->map(function (Stay $s) use ($showSales): array {
            $reversed = $s->folioLines->whereNotNull('reversal_of_id')->pluck('reversal_of_id')->all();
            $standing = $s->folioLines->whereNull('reversal_of_id')->reject(fn (FolioLine $l): bool => in_array($l->id, $reversed, true));
            $availed = $standing->groupBy('description')->map(fn ($lines, string $description): array => [
                'item' => $description,
                'kind' => $lines->first()->kind->value,
                'count' => $lines->sum(fn (FolioLine $l): int => max(1, (int) $l->quantity)),
                'amount' => $showSales ? $lines->sum(fn (FolioLine $l): int => $l->amount->centavos()) : null,
            ])->values()->all();

            return [
                'id' => $s->id,
                'code' => $s->code,
                'room' => $s->room?->number,
                'guest' => $s->guest_name,
                'state' => $s->state->value,
                'checked_in_at' => $s->checked_in_at?->toIso8601String(),
                'checked_out_at' => $s->checked_out_at?->toIso8601String(),
                'availed' => $availed,
                'charged' => $showSales ? array_sum(array_column($availed, 'amount')) : null,
            ];
        })->values()->all();

        $result = ['counts' => $counts, 'guests' => $guests, 'shows_sales' => $showSales];

        if ($showSales) {
            $sales = (array) ($this->reports->recompute($shift)['sales'] ?? []);
            $result['sales'] = array_map(fn ($v): int => is_int($v) ? $v : 0, $sales);
        }

        return $result;
    }
}
