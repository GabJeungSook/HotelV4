<?php

declare(strict_types=1);

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** The roomboy's On duty / Off duty switch (Gab, 2026-12-07). */
final class DutyRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return ['on' => ['required', 'boolean']];
    }
}
