<?php

declare(strict_types=1);

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** Cancel a hall booking: a reason and a supervisor's PIN. Validation only; the action checks the approver. */
final class HallCancelRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'reason' => ['required', 'string', 'max:255'],
            'approver_id' => ['required', 'integer'],
            'pin' => ['required', 'digits:4'],
            'refund' => ['sometimes', 'boolean'],
        ];
    }
}
