# CLAUDE.md

Homi is a hotel management system for small Philippine hotels, inns and pension houses that sell rooms by the hour, overnight, or both. One installation serves one owner with one or more branches. Front desk staff work on a desktop browser, guests on an optional lobby kiosk, housekeepers on their phones, and back office, admin and owner on desktop. It replaces HotelV2, which failed in production; the rebuild rests on three rules: **money is written once to an append-only ledger, a shift is a real record that every peso points to, and a room can have only one open stay.**

## Docs index

| File | Read it when |
|---|---|
| [docs/mockup/hotel-mockup.html](docs/mockup/hotel-mockup.html) | Building or changing any screen. Screen numbers there (1–63 plus 2b, 4b, 4c, 31b, 37a, 37b, 37c, 38b) are used everywhere. |
| [docs/PRD.md](docs/PRD.md) | You need the what and why, a feature's requirements (FR numbers), or the open decisions (§12). |
| [docs/TRD.md](docs/TRD.md) | Before writing any code: stack, architecture rules, pricing and cash formulas, Z-report, dashboards, shift safeguards, tests required. **Wins on technical conflicts.** |
| [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md) | Touching a migration, model, query or business transaction. **Wins on table and column names.** |
| [docs/SYSTEM_DESIGN.md](docs/SYSTEM_DESIGN.md) | Deciding where code goes: folder tree, layers, components, sequence diagrams. |
| [docs/APP_FLOW.md](docs/APP_FLOW.md) | Routes, role homes, navigation, step-by-step flows, state machines, edge cases, screen inventory. |
| [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) | Colours, type, spacing, the Nuxt UI theme, every component of our own and its states. |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Finding the current phase and its checklist. |
| [docs/ASSETS.md](docs/ASSETS.md) | Fonts, icons, logo and their fallbacks. |
| [docs/GO_LIVE.md](docs/GO_LIVE.md) | Taking a branch live: server setup, the scheduler + queue, backups, verification and the pilot; §11 local server + cloud copy (one writer at a time). |
| [docs/SERVER_SETUP.md](docs/SERVER_SETUP.md) | You are Claude Code on the office/hotel Linux server: install and deploy Homi on the LAN and run the offline test. |
| [START_HERE.md](START_HERE.md) | Setup steps and the prompt to run for each phase (for Gab). |
| [docs/proposals/SELF_SERVICE_MODE.md](docs/proposals/SELF_SERVICE_MODE.md) | Gab mentions "the new plan", self-service, no front desk, online booking, payment gateway, door locks, QR or face access. **Draft, not approved.** |

## Current work: the new plan (self-service mode)

When Gab says "the new plan" (or anything about the client with no front desk), this is what he means. Context from the planning session of 16 Dec 2026:

- **The request:** Gab's boss met a client who wants a hotel with **no front desk**. Guests book and pay online, go straight to the room, and open the door by **QR code or face recognition**.
- **Update 17 Dec 2026, the client's real business:** 60 Airbnb-style rental units he owns, in several cities. Guests book only on the Homi site, overnight and multi-night only (defaults 1 night minimum, 2:00 PM check-in, 12:00 NN check-out), online payments only, help by phone. No guard, gate, hourly stays or food; those hotel-version ideas are parked in the proposal's §12.
- **Already decided:** we choose the lock brand (TTLock-based recommended, one gateway per unit; QR code as the door key, keypad PIN as backup); the client accepts the payment gateway fees and lock costs.
- **Gab's main worry:** that switching this mode on breaks the reports. The answer is in the proposal: every peso still goes to a shift (an automatic online shift with no drawer), and step 12a goes first, building payment-method lists from the enum, plus a test that fails if a method is missing from any report. The lists named today are in `ReportService.php:135` and `:288`, `Reports/ZPaper.php:62` and `:273`, and `Reports/ShiftReaders.php:238`.
- **Status:** a proposal only. It adds a phase 12 after v1.0.0 and moves online booking, the payment gateway and remote approval from the PRD's "Later" list into scope.

What to do when Gab brings it up:

1. Read the proposal in full, then check it against the code and docs (TRD, DATABASE_SCHEMA, `ReportService`, `ZPaper`, `CurrentShift`). Tell him what it gets wrong or misses.
2. Go through the open questions in its §9 with him, and add any that are missing.
3. List the docs and mockup frames that must change before phase 12 starts (mockup and docs first, then code).
4. **Write no code for it** until Gab says the plan is approved. Golden rule 1 still applies: phase 12 comes after the open phase 10 boxes unless Gab decides otherwise.

## Stack

- PHP 8.3, Laravel 13, MySQL 8.0 (tests on MySQL too, never SQLite)
- Inertia 3 + Vue 3 (`<script setup>`), Vite 8, Tailwind CSS 4
- Nuxt UI v4 (component library, Lucide icons included), `@vueuse/core`, `date-fns`
- `barryvdh/laravel-dompdf` for PDF exports
- Pest 4, Pint, Larastan level 6, Vitest 5
- Database driver for queue, cache and sessions; polling for live updates

**Not allowed:** Livewire, Jetstream, Fortify, Filament, WireUI, websockets or Pusher, spatie/laravel-permission, any chart, table or date-picker library, any paid service, any new package not listed in TRD §2.

**Design reference:** the owner's Euphoria system, `v2-pos` branch, is the reference for the level of finish; copy structure and conventions, not its palette.

## Golden rules

1. **Build phase by phase.** Do only the current phase in docs/ROADMAP.md. Stop when its checklist and "Done when" line are met.
2. **Match the mockup.** Every screen is built from its numbered frame. Put `<!-- Mockup N -->` at the top of the page component. If the mockup and a doc disagree, stop and ask.
3. **Never edit or delete a money row.** `folio_lines`, `payments`, `payment_allocations`, `stock_movements`, `cash_counts` and `shift_forwarded_stays` are append-only. A correction is a new reversing row with a reason.
4. **Every money row carries the open shift and the person.** Get the shift from `CurrentShift` inside the transaction, never from the clock, the browser or the user row; `created_by` is whoever is signed on at that computer. Logging out never closes a shift.
5. **One business action = one Action class = one database transaction**, with locks in the order in DATABASE_SCHEMA §8. No business logic in controllers or Vue.
6. **Prices come from `PricingService` only.** A missing rate throws; nothing is ever charged ₱0 by default. Money is integer centavos through `Money`; no floats.
7. **Reports read the ledger through `ReportService` only.** A closed shift's figures come from its frozen `totals`, its Z number and `shift_forwarded_stays`; a closed day's from `day_closings`. Never recalculate a closed shift. Every format of a report (screen, slip, PDF, CSV) renders the same builder array.
8. **Dashboards and Stats read the summary tables only**, plus live state bounded to now. They never aggregate the ledgers in a request, and closed-shift reports never read the summary tables.
9. **The count stays blind.** Front desk props never carry expected cash or collected amounts for an open shift; the server leaves them out, not the template.
10. **Room status changes only through `RoomStatusService`.** The database enforces one active stay per room; turn the duplicate-key error into the "room just taken" dialog (53).
11. **Time comes from `Clock`.** No `now()` in `app/`. Store UTC, show Asia/Manila. Use `expected_checkout_at` and `checked_out_at` for what their names say.
12. **Nuxt UI components first, our own components only where Nuxt UI has none; tokens only.** No one-off buttons, no hex colours in pages, charts from `Components/Charts`.
13. **Everything is branch-scoped.** Operational models use `BelongsToBranch`. Per-branch values come from `branches`; nothing about a specific hotel is hard-coded.
14. **Tests first for rules.** Every Action and every formula has the tests listed in TRD §10. Before saying a phase is done, run the full check below and report the real result.

## Commands

```bash
composer install && npm ci          # install
cp .env.example .env && php artisan key:generate
php artisan migrate:fresh --seed    # rebuild the database with sample data
composer run dev                    # serve + queue + vite + scheduler (hold expiry, summaries)
php artisan test                    # Pest (needs the hotelv4_test MySQL database)
npm run test                        # Vitest
./vendor/bin/pint --test            # code style check
./vendor/bin/phpstan analyse        # static analysis
npm run build                       # production assets

# full check before a phase is done
./vendor/bin/pint --test && ./vendor/bin/phpstan analyse && php artisan test && npm run test && npm run build
```

## Folder map

```
app/Actions/        one class per business action (Stays, Shifts, Pos, Housekeeping, Owner, Auth)
app/Services/       PricingService, CashMath, RoomRotation, RoomStatusService, ReportService, DashboardService, StatsService, CurrentShift, CurrentBranch
app/Summaries/      summary tables: RebuildSummaries, CheckSummaries and what they share
app/Queries/        read-side queries (BoardQuery, StayQuery, ShiftQuery, ReportQuery, …)
app/Enums/          every status and kind
app/Models/         Eloquent models, $fillable + casts, BelongsToBranch, AppendOnly
app/Support/        Clock, Money
app/Http/           thin controllers, form requests, role middleware, policies
resources/js/Pages/ one Vue page per route (Welcome, Auth, Dashboard, Stats, Shift, Board, Stays, Pos, Stock, Kiosk, Housekeeping, Reservations, Reports, Admin, Owner)
resources/js/Components/         our own components (RoomTable, MoneyInput, PinPad, StatCard, Slip, …)
resources/js/Components/Charts/  VBars, HBars, Shares, HeatGrid, Spark
database/migrations/      one per table, order in DATABASE_SCHEMA §6
tests/Unit, tests/Feature, tests/Reconciliation, tests/Arch
docs/               all documentation and the mockup
```

Full tree: docs/SYSTEM_DESIGN.md §3.

## Owner notes

- Owner and developer: Gab. Usual stack is Laravel and Flutter; this project is web only.
- The old system lives in `../HotelV2` and is **reference only**. Do not copy its code, schema or data. Its lessons are in docs/PRD.md §2.
- "Hotel Dalisay GenSan" and every person and price in the seeders are made up.
- The product is **Homi**. Logo files are in `resources/images/brand/` and the brand blue is `#009EF5` (see docs/DESIGN_SYSTEM.md §2). The name is one config value (`config/hotel.php` → `name`).
- Budget is ₱0 for paid services.

## Open decisions

Open decisions are in docs/PRD.md §12. None of them blocks phases 0–10. If a task seems to depend on one of them, or on anything the docs do not answer, **ask before building it**.
