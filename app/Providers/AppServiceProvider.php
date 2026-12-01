<?php

declare(strict_types=1);

namespace App\Providers;

use App\Services\CurrentBranch;
use App\Services\ShiftCalendar;
use App\Summaries\SummaryDays;
use App\Support\Clock;
use App\Support\Transaction;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(Clock::class);

        // One per request or job: the branch an owner opened lives in that request's session.
        $this->app->scoped(CurrentBranch::class);

        // Tracks the outermost action transaction and the writes that must outlive a rollback.
        $this->app->scoped(Transaction::class);

        // Collects the branch-days a transaction made dirty and writes them after it commits.
        $this->app->scoped(SummaryDays::class);

        $this->app->singleton(ShiftCalendar::class, fn (): ShiftCalendar => new ShiftCalendar(Clock::displayTimezone()));
    }

    public function boot(): void
    {
        Model::preventLazyLoading(! $this->app->isProduction());

        // Ledger rows and state changes mark their business day for the summary rebuild (TRD §4.11).
        SummaryDays::listen();

        // A guard per computer against guessing many accounts; each account also locks after
        // five wrong passwords for 15 minutes (users.locked_until, TRD §9).
        RateLimiter::for('login', fn (Request $request): Limit => Limit::perMinute(30)->by((string) $request->ip()));
        // The unlock form checks a supervisor's or admin's password, switch-user a member's PIN:
        // neither counts wrong tries against that person, so both are throttled per computer
        // and per signed-in user (QA 2026-12-01).
        RateLimiter::for('pin-unlock', fn (Request $request): array => [
            Limit::perMinute(5)->by('unlock-user:'.($request->user()->id ?? $request->ip())),
            Limit::perMinute(5)->by('unlock-ip:'.$request->ip()),
        ]);
        RateLimiter::for('switch-user', fn (Request $request): array => [
            Limit::perMinute(10)->by('switch-user:'.($request->user()->id ?? $request->ip())),
            Limit::perMinute(10)->by('switch-ip:'.$request->ip()),
        ]);
    }
}
