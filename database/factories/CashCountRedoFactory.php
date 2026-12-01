<?php

declare(strict_types=1);

namespace Database\Factories;

use App\Enums\ApprovalAction;
use App\Models\Approval;
use App\Models\CashCount;
use App\Models\CashCountRedo;
use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;

/** @extends Factory<CashCountRedo> */
class CashCountRedoFactory extends Factory
{
    public function definition(): array
    {
        return [
            'cash_count_id' => CashCount::factory(),
            'approval_id' => Approval::factory()->state(['action' => ApprovalAction::RedoCount, 'subject_type' => 'shift_session']),
            'created_by' => User::factory(),
            'created_at' => '2026-11-11 12:05:00',
        ];
    }
}
