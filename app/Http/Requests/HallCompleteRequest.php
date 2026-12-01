<?php

declare(strict_types=1);

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** Complete a hall booking, with the balance paid now (amount > 0) or nothing to pay. Validation only. */
final class HallCompleteRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'amount' => ['nullable', 'integer', 'min:0', 'max:100000000'],
            'method' => ['nullable', 'required_unless:amount,0,null', 'string', 'in:cash,gcash,card'],
            'reference_no' => ['nullable', 'required_if:method,gcash,card', 'string', 'max:40'],
        ];
    }
}
