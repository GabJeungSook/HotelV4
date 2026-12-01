<?php

declare(strict_types=1);

namespace App\Support;

/**
 * A guest's name as the lobby kiosk shows it (Gab, 2026-12-01): enough for the guest to know it
 * is their stay, not enough for a passer-by to read it. "Juan Dela Cruz" → "J*** C.",
 * "Ana" → "A***".
 */
final class GuestName
{
    public static function mask(?string $name): string
    {
        $words = preg_split('/\s+/u', trim((string) $name), -1, PREG_SPLIT_NO_EMPTY) ?: [];

        if ($words === []) {
            return '';
        }

        $first = mb_strtoupper(mb_substr($words[0], 0, 1)).'***';

        return count($words) === 1 ? $first : $first.' '.mb_strtoupper(mb_substr($words[count($words) - 1], 0, 1)).'.';
    }
}
