<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/**
 * approvals.action gains 'non_cash_refund': a supervisor PIN to hand back in cash a deposit that
 * was paid by GCash or card (Gab, 2026-12-01 — refunds stay cash, with a warning and a PIN).
 */
return new class extends Migration
{
    public function up(): void
    {
        DB::statement("ALTER TABLE approvals MODIFY action ENUM('transfer','void_line','cancel_stay','void_cash_movement','void_sale','force_close_shift','close_without_handover','cancel_reservation','refund_no_show','change_shift_period','approve_variance','reason_requires_manager','cancel_hall_booking','redo_count','non_cash_refund') NOT NULL");
    }

    public function down(): void
    {
        DB::statement("ALTER TABLE approvals MODIFY action ENUM('transfer','void_line','cancel_stay','void_cash_movement','void_sale','force_close_shift','close_without_handover','cancel_reservation','refund_no_show','change_shift_period','approve_variance','reason_requires_manager','cancel_hall_booking','redo_count') NOT NULL");
    }
};
