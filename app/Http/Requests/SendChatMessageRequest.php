<?php

declare(strict_types=1);

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** A chat message: a quick reply key, typed text (up to 500 characters), or both; a room is optional. */
final class SendChatMessageRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'quick' => ['nullable', 'string', 'max:40'],
            'body' => ['nullable', 'required_without:quick', 'string', 'max:500'],
            'room_id' => ['nullable', 'integer'],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return ['body.required_without' => 'Type a message first.', 'body.max' => 'Keep it under 500 characters.'];
    }
}
