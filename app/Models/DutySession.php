<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\DutyEndReason;
use App\Models\Concerns\BelongsToBranch;
use Database\Factories\DutySessionFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * One stretch of a roomboy being on duty (Gab, 2026-12-07): from "On duty" to "Off duty" (by
 * themselves, the desk, or automatically after max_duty_hours). `ended_at` is NULL while open.
 */
class DutySession extends Model
{
    use BelongsToBranch;

    /** @use HasFactory<DutySessionFactory> */
    use HasFactory;

    public $timestamps = false;

    protected $fillable = ['branch_id', 'user_id', 'started_at', 'ended_at', 'ended_by', 'end_reason'];

    protected function casts(): array
    {
        return [
            'started_at' => 'immutable_datetime',
            'ended_at' => 'immutable_datetime',
            'end_reason' => DutyEndReason::class,
        ];
    }

    /** @return BelongsTo<User, $this> */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
