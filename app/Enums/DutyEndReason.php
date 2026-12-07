<?php

declare(strict_types=1);

namespace App\Enums;

/** How a roomboy's duty session ended (duty_sessions.end_reason). */
enum DutyEndReason: string
{
    case Roomboy = 'roomboy';
    case Desk = 'desk';
    case Auto = 'auto';

    public function label(): string
    {
        return match ($this) {
            self::Roomboy => 'Went off duty',
            self::Desk => 'Set off duty by the desk',
            self::Auto => 'Off duty automatically',
        };
    }
}
