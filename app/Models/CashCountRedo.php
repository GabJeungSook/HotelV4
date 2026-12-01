<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\AppendOnly;
use Database\Factories\CashCountRedoFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * A blind count that was redone with a supervisor PIN (Gab, 2026-12-01). The count it points at
 * is kept as it was and is no longer the shift's current count. Append-only.
 */
class CashCountRedo extends Model
{
    use AppendOnly;

    /** @use HasFactory<CashCountRedoFactory> */
    use HasFactory;

    public const UPDATED_AT = null;

    protected $fillable = ['cash_count_id', 'approval_id', 'created_by', 'created_at'];

    protected function casts(): array
    {
        return ['created_at' => 'immutable_datetime'];
    }

    /** @return BelongsTo<CashCount, $this> */
    public function cashCount(): BelongsTo
    {
        return $this->belongsTo(CashCount::class);
    }
}
