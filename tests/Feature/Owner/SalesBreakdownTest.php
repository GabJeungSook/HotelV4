<?php

declare(strict_types=1);

use App\Actions\Stays\AddCharges;
use App\Actions\Stays\VoidLine;
use App\Enums\LineKind;
use App\Enums\ReasonKind;
use App\Models\FolioLine;
use App\Models\ShiftSession;
use App\Models\User;
use App\Services\Reports\Totals;
use App\Services\ReportService;
use Database\Seeders\DatabaseSeeder;
use Tests\Support\Hotel;

/*
| The owner summary's Rooms and Extras breakdown (39) reads the same closed shifts as the
| figures, so its parts add up to them (QA 2026-12-01): a void inside the range nets out, a void
| made later (outside the range) does not take the sale away from the range.
*/

beforeEach(function (): void {
    $this->seed(DatabaseSeeder::class);
    $this->freezeClock('2026-11-12 01:00:00'); // 9:00 AM Manila
});

it('nets voids inside the range, keeps sales voided after it, and adds up to the summary', function (): void {
    Hotel::openShift();
    $stay = Hotel::checkIn('101', 6);
    $chips = Hotel::product('Chips');
    app(AddCharges::class)->handle(Hotel::frontdesk(), $stay->fresh(), [$chips->id => 1]);
    app(AddCharges::class)->handle(Hotel::frontdesk(), $stay->fresh(), [$chips->id => 1]);
    $lines = FolioLine::query()->where('stay_id', $stay->id)->where('kind', LineKind::FoodDrink)->orderBy('id')->get();
    $void = fn (FolioLine $line, User $by) => app(VoidLine::class)->handle($by, $line, Hotel::reason(ReasonKind::VoidLine, 'Typed wrong amount'), Hotel::supervisor(), Hotel::PIN, Hotel::device());

    $void($lines[0], Hotel::frontdesk()); // voided in the same shift: nets out
    Hotel::closeAndHandOver(Hotel::user('mark.sumagaysay'));
    $closed = ShiftSession::query()->where('status', 'closed')->sole();
    $void($lines[1]->fresh(), Hotel::user('mark.sumagaysay')); // voided in the next shift, still open: outside the range

    $parts = app(ReportService::class)->salesBreakdown([Hotel::branch()->id], '2026-11-12', '2026-11-12');
    $extras = collect($parts['extras'])->keyBy('name');

    expect($extras->has('Void: Chips'))->toBeFalse()
        ->and($extras['Chips']['amount'] ?? null)->toBe($chips->price_amount?->centavos())
        ->and(array_sum(array_column([...$parts['rooms'], ...$parts['extras']], 'amount')))->toBe(Totals::int($closed->totals, 'sales.total'));
});
