# Proposal — Self-service mode for rental units (no front desk)

| | |
|---|---|
| Status | **Rewritten 17 Dec 2026 for the client's real business: 60 rental units in several cities. Plan agreed by Gab on 17 Dec 2026**, including face recognition as a planned option. Waiting on the client's remaining answers (§10.2). Nothing is built. |
| Date | 16 December 2026; updated 17 December 2026 (daily shift, mode switching, Gab's decisions); rewritten 17 December 2026 after the client's answers. |
| Asked by | Client (via Gab and his boss): no front desk; guests book and pay online and open the door themselves; track every unit in one system. |
| The client | Owns **60 Airbnb-style units in several cities**, all his own (no units managed for other owners). Guests book **only on the Homi booking site**, not on Airbnb. **Overnight and multi-night stays only.** **Online payments only.** Guests with a problem **call by phone**. |
| Changes | PRD §5.2 and §5.3 (online booking, payment gateway and remote approval move from "Later" into scope), TRD, DATABASE_SCHEMA, APP_FLOW, new mockup frames, ROADMAP phase 12. Per CLAUDE.md, the mockup and the docs change first, then the code. |

The first version of this proposal (commit `5997d03`) was written for a hotel building with hourly stays, a guard at the gate and staff on site. That design is not lost; what is parked from it is listed in §12.

## 1. How the business maps onto Homi

| The client's world | In Homi | Notes |
|---|---|---|
| The whole business | One installation, one owner | As today. |
| A city | **A branch** (recommended) | Each city gets its own daily report, its own cleaners and its own stay numbers (`code_prefix`, for example `GSC`, `DVO`). The owner already sees every branch together on the dashboard and in Stats. |
| A unit | **A room** | Each unit is its own listing: name, photos, description, address, map pin, directions, Wi-Fi, house rules, maximum guests and its own door lock (§7). |
| A kind of unit (Studio, 1-Bedroom, 2-Bedroom) | **A room type** | Gives the default nightly rate. A unit can override it with the existing per-room rate (shipped 24 Nov 2026). |
| A building with several units | Optional grouping (§10.1, open point) | Useful for cleaners' routes and building rules. |

**Why a branch per city, not one branch for everything:** cleaners, staff and reports in Homi are already scoped by branch, so a cleaner in Davao never sees General Santos units, and each city's money closes separately. One branch for 60 units in several cities would put every cleaner on one list and every peso in one report with no way to split it except by unit. If the client prefers one report for everything, the owner's all-branch view already gives it.

**Already in Homi and reused:** overnight check-in and check-out times per branch (the defaults are already **2:00 PM and 12:00 NN**, exactly the client's); multi-night pricing in `PricingService`; per-room rates; reservations with money paid ahead (`ReserveRoom`, which already checks a specific room is free for the dates); housekeeping, chat and the duty switch; the owner's multi-branch views. `hourly_enabled` is simply off for these branches.

## 2. The guest journey

1. **Browse.** On their phone, the guest opens the booking site, picks a **city**, then **check-in and check-out dates** and the number of guests. The site shows **only units that are free for every night** of those dates, with photos, the nightly price, the total and the unit's area (the exact address is shown only after payment). Taken units are not shown; a unit's own calendar shows its booked nights greyed out, so the guest never picks a date and is then told it is unavailable.
2. **Pick a unit.** The guest books a **specific unit**. Unlike the hotel version, a unit is not swapped for another one: it is a different address, so a move is only ever offered, never done to the guest (§3).
3. **Stay rules.** Each booking respects the **minimum nights** (default **1**, per branch, with a per-unit override) and the check-in and check-out times (default **2:00 PM and 12:00 NN**, per branch, with a per-unit override). Gab: these can be changed by the client; the defaults are the client's.
4. **Pay.** The unit is held for 15 minutes while the guest pays by GCash, Maya, QR Ph or card. The booking exists only once the gateway confirms the payment. If the hold runs out unpaid, the dates go back on sale. **The whole stay is paid at booking**; there is no "pay on arrival".
5. **"My stay" link.** The guest gets an SMS (and email if given) with a link to their "My stay" page: booking code, the unit's **address, map pin and directions**, building instructions (for example "register with the condo guard, show this page"), Wi-Fi, house rules, the **door QR code**, the check-in and check-out times, and the **phone number to call** for help.
6. **Door access by QR code** (Gab, 17 Dec 2026, as in the first plan). From check-in time on the first day until check-out time on the last day, the guest holds the **QR code on "My stay"** up to the lock's scanner and the door opens (§7). Companions use the **same QR** (the guest can share the "My stay" link or a screenshot). A **6-digit PIN on the keypad** is the backup, given by support when the phone is dead or lost (§2.1).
   - **Face (optional, where the unit's lock has a face reader).** After payment, "My stay" offers "Open the door with your face": the guest who booked reads the consent notice, agrees and takes a selfie. It works for the same dates as the QR. The QR always works; face is never required (§7.4).
7. **Check-in = the first unlock.** The first door unlock checks the guest in, recorded as an ordinary `CheckInGuest` by the branch's system user. If the lock cannot report it (the unit's Wi-Fi is down), the stay is checked in at the check-in time anyway, because the nights are already paid. Early check-in: see §3.
8. **Not arrived.** A prepaid guest is **not released as a no-show the same night**: they paid for the nights, and may arrive at midnight. If there is still no unlock by **10:00 AM the next day**, the stay shows "Not arrived" on the support screen so someone calls the guest. The unit stays theirs. What happens to the money for a booking nobody uses is parked with refunds (§5).
9. **During the stay, from "My stay":** **extend by whole nights** if the following nights are free (§3), and **send a request or report a problem** (towels, a broken aircon). Requests reach the branch's support person through the existing chat and alerts. There is no food ordering.
10. **Reminders.** The evening before check-out and on the morning of check-out, the guest gets a message with the check-out time and an Extend button when the unit is free the next night.
11. **Check-out.** The guest taps "Check out" on "My stay", or check-out time arrives. The QR (and any PIN) stops working **15 minutes after check-out time** (a short grace for packing), the stay is checked out by the system user, and the unit becomes **To inspect** with a cleaning task for that city's cleaners.
12. **Final check and damages.** The cleaner's first step in the unit is a short check. A damage is picked from a **damage price list** (a price is never typed; anything not on the list needs a supervisor's approval by PIN) and appears on "My stay" with a Pay button and an SMS. Paid: the stay closes balanced. Unpaid: the stay closes with the balance owing and goes on the attention list (49), and the guest's **mobile number is flagged** so it cannot book again until paid. There is **no deposit** (decided 17 Dec 2026).
13. **Clean and back on sale.** The cleaner cleans and finishes as today; `RoomStatusService` sets the unit Available. Its future nights were never off sale: a booking for tonight can already exist (§3).

### 2.1 A guest with a problem: help by phone

Gab: guests with a problem call by phone. There is no staff member at the unit.

1. The guest calls the **support number** shown on "My stay", in every SMS and on a card inside the unit.
2. The person answering opens **"Help a guest"** in Homi (desktop or phone browser) and finds the booking by **booking code, guest name or unit**.
3. Before giving anything, they check the guest's name **and the last 4 digits of the mobile number used to book**. Name and unit alone are not enough.
4. They can: **resend the "My stay" link** to the booked mobile; **give a temporary PIN** valid only until check-out (works even when the unit's Wi-Fi is down, §7); add a note; or send a cleaner or a repair person.
5. Every PIN given, every resend and every failed check is recorded with who did it, when and for which stay, like PIN approvals today. Several wrong last-4 tries on one stay alert the owner.

A **dead or lost phone** means no QR, and the guest must find another phone to call. The temporary PIN then works on the keypad with no phone at all. The card inside the unit (and at the building's guard desk, if the building allows it) shows the support number.

## 3. Nights, turnover and extensions

**Availability.** A unit is free for check-in day D1 and check-out day D2 if no stay or paid booking covers any night from D1 to D2 − 1, and the unit is not in Maintenance. Stays are stored with exact times (`arrival_at` 2:00 PM, `expected_checkout_at` 12:00 NN), so the existing overlap check in `ReserveRoom` already allows a check-out and a check-in on the same day.

**Same-day turnover.** With the defaults, a guest leaving at 12:00 NN and a guest arriving at 2:00 PM leave **2 hours** for the cleaner to travel to the unit and clean it. That is why the hotel version's "turnover gap" is no longer needed. What still needs a rule:

| Situation | What happens |
|---|---|
| The cleaning is not finished by 1:30 PM and a guest arrives today | The branch's support person and supervisor get an alert. The arriving guest's QR still starts at 2:00 PM (it was set on the lock at booking), so the alert is what prevents a guest from walking into a dirty unit. |
| A guest is still inside after check-out time | The QR has stopped working, so they cannot come back in once they leave. The cleaner arrives and asks them to leave; support is alerted. **No automatic overtime charge** (D5 kept). |
| Late check-out wanted | Not in the first version. Can be added later as a paid add-on, offered only when nobody arrives that day. |
| Early check-in wanted | Not in the first version. Can be added later: offered only when the unit was empty the night before and is already clean. |
| A unit breaks before a guest arrives (no water, broken aircon) | Support moves the booking to **another free unit in the same city** of the same type or better, at no extra charge, **only after the guest agrees** by phone or from a link; the door QR moves with it (a new QR for the new unit) and the guest gets the new address. If nothing is free, the booking is cancelled and refunded (refund rules parked, §5). |

**Extending.** By whole nights only. The guest who wants another night:

1. **The next night is free:** they pay from "My stay" and the stay is extended; the QR's end date moves on the lock.
2. **The next night is booked:** the unit is never taken from the guest who booked first. "My stay" offers **other free units in the same city** for the extra nights ("Unit 12B, Banilad, is free until 22 Dec"). If the guest takes it, it is a **new booking** at that unit's price; they move themselves at check-out time.
3. **Avoiding the complaint:** from check-in, "My stay" shows **"You can extend this unit until: 20 Dec"** (or "This unit is booked tomorrow; it cannot be extended"), and the check-out reminders say the same, so nobody finds out at the last minute.

## 4. Rules that do not change

- The two ledgers stay append-only. `folio_lines` and `payments` are never edited, and a correction is a reversing row.
- **Every peso still belongs to a shift** (§5.1), and every money row records a person.
- There is still one open stay per room. A booking takes its unit through `ReserveRoom`'s date check and, once in-house, the `stays_one_active_per_room` index, so the website and two guests can never get the same unit for the same night.
- Prices still come from `PricingService` only. The booking site never sends a price.
- Reports still read the ledger through `ReportService`, and a closed shift is still frozen.

## 5. Money

### 5.1 One automatic shift per calendar day

Today a payment is refused when no shift is open (`CurrentShift::for` → `NoOpenShift`). Nobody opens a shift for these units, so a booking paid at 3 AM would be refused.

**What Gab wants (17 Dec 2026):** no shifts as far as anyone can see. Every transaction belongs to its **calendar day** in Asia/Manila: a transaction recorded at 11:59 PM belongs to that day, and one recorded at 12:01 AM belongs to the next.

**How we build it: keep a shift underneath, one per day per branch.** Dropping the shift entirely was considered and rejected. `shift_session_id` is NOT NULL on `folio_lines`, `payments`, `pos_orders` and `cash_movements`, about 46 files in `app/` use it, and the Z number, chained grand total, frozen `totals`, forwarded stays, nightly reconcile, the 8 invariants and the summary tables are all keyed on it. Without it every report would need a second "group by date" path and a second way to freeze a closed day. Two ways of counting money is the exact risk this proposal must avoid. A shift row per day costs 365 rows a year per city.

| | Staffed branch (today) | Self-service branch |
|---|---|---|
| Period | The branch's `shift_definitions` | One fixed period per calendar day, 12:00 AM–12:00 AM Asia/Manila |
| Who opens the shift | A front desk user (2) | The scheduler, at 12:00 AM |
| Who records the money | The person signed on at that computer | A per-branch **system user** ("Online booking"), which cannot sign in. Staff actions (a damage, a temporary PIN) record that staff member. |
| Drawer, blind count, handover | Yes | **None.** No cash: `expected_cash = 0`, `counted_cash = 0`, variance 0 |
| Close | The 4-step wizard (22–25) | `CloseOnlineShift` at 12:00 AM: forwarded stays, Z number, chained grand total and frozen `totals`, exactly as in DATABASE_SCHEMA §8.10, **in the same transaction that opens the next day's shift** |
| What people see | "Shift", Z-report (37b) | The word "shift" is hidden. Screens and papers say **"Daily report"**; the money section shows **collected online by channel**. |
| Day close (38b) | Back office runs `CloseDay` | The scheduler runs `CloseDay` right after `CloseOnlineShift` |

**Which day a transaction belongs to.** The day it is **recorded** in Homi, by `Clock`, inside the transaction. A guest who pays at 11:59:58 PM but whose gateway webhook arrives at 12:00:03 AM is recorded on the next day. The gateway's own paid time is stored for matching payouts but never decides the day. A closed day is never reopened.

**If the scheduler misses midnight.** For an online shift, `CurrentShift` checks inside the transaction whether the open shift's day has ended; if so it runs `CloseOnlineShift` and opens today's shift first, in the same transaction. Whichever comes first, the scheduler or the first transaction of the day, does the rollover; the shift lock makes it happen once. The four-hour lock of FR2.17 does **not** apply to online shifts, because the gateway has already taken the guest's money. If the rollover fails, the gateway retries the webhook and the owner is alerted. Tests: rollover by the scheduler, by the first webhook, both at once (exactly one new day), and a day with no transactions (closed with a ₱0 Z-report so Z numbers stay consecutive).

New: `shift_sessions.mode ENUM('staffed','online')`. FR2.17 ("the app never closes a shift by itself") gets a written exception for online shifts. **Approved in principle by Gab on 17 Dec 2026.**

**Strictly cashless.** Nobody at the unit takes cash. Extra nights and damages are paid online from "My stay", or by a QR Ph link staff send by SMS.

### 5.2 Two numbers for "track it all": collected and earned

Bookings are paid days or weeks before the stay, so the client will see two different and both correct figures:

| | **Collected** (Daily report) | **Earned** (per-unit report, new) |
|---|---|---|
| Question it answers | How much money came in today? | How much did each unit make on each night? |
| Example: ₱6,000 for 3 nights, 20–23 Dec, paid on 1 Dec | ₱6,000 on **1 Dec** | ₱2,000 on each of **20, 21 and 22 Dec**, on that unit |
| Source | The ledger by recording day, as today | The ledger's room lines spread over the nights they pay for, written to a new summary table (`daily_unit_summaries`) |

Both read the same ledger rows, so they always agree over time; they differ only in which day a peso is shown on. Reports and screens label them clearly so nobody thinks money is missing.

### 5.3 Payments (payment gateway)

- **New method:** `payments.method = 'online'`, plus `payments.channel` (`gcash`, `maya`, `qrph`, `card`) so reports can still split by how guests paid. `gateway_ref` is unique, so a webhook that arrives twice cannot record a payment twice.
- **Every booking is a reservation paid in full ahead**, using the existing `ReserveRoom` with money paid ahead (written today as a guest deposit on the open shift). It becomes an in-house stay at the first unlock (§2, step 7).
- **Flow:** the booking takes the unit as a **pending hold** with a payment deadline (15 minutes). The gateway checkout opens. The **gateway webhook** (not the browser) confirms the payment, and a new `ConfirmOnlineBooking` action writes the reservation, its room line and the payment on today's online shift. An unpaid hold expires through the scheduled job (every minute); with no front desk the scheduler is the only thing expiring holds, so a stopped scheduler is alerted.
- **Payment arrives after the hold expired:** if the unit is still free for those nights, the booking is completed. If not, the money is refunded automatically and the case appears on the attention list (49).
- **No automatic no-show release** for paid online bookings (§2, step 8). The existing `ReleaseNoShows` job must skip them; this gets its own test.
- **Refunds and cancellations are parked** (Gab, 17 Dec 2026). Everything here about refunds is a placeholder.
- **Gateway choice:** PayMongo is the first candidate (GCash, Maya, QR Ph, cards, webhooks), with Xendit or Maya Business as alternatives. Fees are roughly 1.5–3.5% depending on channel ([PayMongo pricing](https://paymongo.com/pricing)); confirm when signing up. The client needs a registered business account.
- **Fees and payouts** are **not sales and not ledger rows**: a sale of ₱1,000 is ₱1,000. Payouts are matched in a separate `gateway_settlements` table and shown on an "Online payouts" report.
- **Dependencies:** the gateway is called with Laravel's HTTP client; no SDK package (TRD §2).

### 5.4 Setting the mode and switching it later

New: `branches.operation_mode ENUM('staffed','self_service')`, also stamped on every shift (`shift_sessions.mode`), so **history never changes meaning**: an old shift keeps the mode it ran in and prints exactly as before. A switch only affects shifts opened after it.

- **While a branch is "Setting up":** the owner picks the mode freely. The client's city branches start as self-service, so this is the normal path.
- **Once a branch is Active:** only the owner can switch, by PIN (new approval action `change_operation_mode`), recorded in the audit log and in `branch_mode_changes`. `ChangeOperationMode` follows `SetBranchStatus`, which already refuses while a shift is open.
- **Staffed → self-service** is refused until the open shift is closed by the wizard, the drawer is empty, no cash key deposit is held, **no guests are in-house** (decided), and every sellable unit has a working lock, the gateway is tested and the system user exists.
- **Self-service → staffed** is refused until today's online shift is closed (the switch runs it) and a front desk user and staffed shift definitions exist.
- Mixing both modes in one day is out of scope; because the mode is stored per shift, it can be added later.

## 6. Why the reports won't break, and what has to change

| Risk | Where | Fix |
|---|---|---|
| Payment methods are listed by name, so a new method would silently be left out of the Z-report | `app/Services/ReportService.php:135` and `:288`, `Reports/ZPaper.php:62` and `:273`, `Reports/ShiftReaders.php:238`, `Reports/DayReaders.php:257` and `:271`, CSV in `Queries/ReportScreenQuery.php:451`. Frozen `totals` keys. The `method` ENUMs on `payments` and `daily_payment_summaries`, and `payments_ref_chk`. About 10 form requests with `in:cash,gcash,card,deposit` and `StayLedger.php:447`. Vue: `SalesOverview`, `DashboardBreakdown`, `Stats/Index`, `Owner/Summary`, `Reports/Shift.vue`. | Build every method list from `PaymentMethod::cases()`. Add a **test that fails the build if any method is missing** from `totals`, the Z paper, the day report, the summaries, the dashboards or the CSV. Do this first (12a). |
| Closed shifts have frozen `totals` with no `online` key | DATABASE_SCHEMA §4.7 | Readers treat a missing key as 0. Invariant 6 must not flag old shifts; own test. |
| `refund` and `deposit_refund` are cash only (a documented rule and code in `CheckOutGuest`, not a CHECK) | DATABASE_SCHEMA §4.12 | Allow `method = 'online'` on refunds, written when the gateway **confirms** the refund. |
| Drawer lines on the papers would show ₱0 | 37, 37b, 26 | Each paper takes `mode` from the frozen totals and leaves the drawer block out for online shifts. |
| Check-ins and check-outs happen without a person | stays, guest roll-forward | Unlock check-in and timed check-out are ordinary `CheckInGuest`/`CheckOutGuest` calls by the system user. |
| Paid-ahead bookings carried for weeks | guest deposits, forwarded stays | A reservation paid ahead is a guest deposit until it becomes a stay, as today; the scripted test (12h) covers bookings paid one month and used the next. |

The safety nets stay on: nightly reconcile, the 8 invariants, `CheckSummaries`, and the Z paper's own check. **Release gate:** the scripted multi-day test (PRD §11.2 item 6) run for self-service branches, covering bookings paid weeks ahead, multi-night stays, an extension, a move to another unit, a damage, a late payment after the hold expired and an unlock check-in, ending with reconcile, invariants and summaries clean.

## 7. Door locks

### 7.1 Integration design

- One interface, `DoorLockProvider` (issue, extend, revoke a credential; read unlock events), with one adapter per brand.
- New tables: `door_locks` (room, provider, device id, gateway, battery and online status), `access_credentials` (stay, room, kind `passcode`/`qr`, valid from and until, revoked at) and `access_events` (each unlock).
- Lock calls are **never inside the money transaction**. They run as a queued job after the booking commits, with retries. A QR that cannot be issued goes on the attention list (49) and alerts support **before the guest arrives**.
- **Validity:** check-in time on the first day until check-out time + 15 minutes on the last day. An extension moves the end; a move to another unit revokes the old QR and issues a new one; check-out and cancellation revoke it.

### 7.2 Recommended: TTLock-based locks, one gateway per unit

- **Why TTLock:** an open cloud API used by property systems, QR codes and keypad PINs with a start and end time, unlock records, and many brands and installers in the Philippines.
- **QR locks.** The lock needs a **QR scanner** (TTLock-based models with a QR reader exist), plus a keypad for the backup PIN. The QR must be **checked on the lock itself**, so it keeps working when the unit's Wi-Fi is down. **Still unconfirmed:** whether TTLock's public API can create a time-limited QR for a stay, how it reaches the lock (through the gateway, or checked offline), and whether it can be revoked early. The sample lock must prove this before 60 locks are bought.
- **Offline backup PINs.** TTLock can create a time-limited PIN **from the lock's own data without the lock being online**; the lock checks it itself. So support's temporary PIN works even when the unit's Wi-Fi is down. Ending a credential early (a cancellation, a guest who leaves early) needs the gateway online.
- **One gateway per unit.** Every unit is at a different address, so each needs its own Wi-Fi gateway (the hotel version shared one per floor). Units already have Wi-Fi for guests. Cost: one gateway per lock, no monthly fee per door.
- **Unlock events** come through the gateway; they drive the check-in (§2, step 7) and the "Not arrived" alert.
- **Face recognition: build ready for it** (Gab, 17 Dec 2026: the client will likely want it). Buy face-capable TTLock models (keypad + face reader) for the units where the client wants it, so no lock has to be replaced later. Face is switched on per unit, only after the legal steps in §7.4.
- **Before buying 60 locks:** buy **one sample lock with a QR scanner, keypad and face reader, and one gateway** and prove booking QR → scan → unlock event → extend → revoke → offline PIN against the real API.

### 7.3 Lock criteria (for any other brand)

1. A **QR scanner** and a keypad; a cloud API that creates, changes and revokes **time-limited QR codes and PINs** remotely and reports unlocks.
2. QR codes and PINs checked on the lock itself (works offline).
3. A gateway at a known price with no mandatory monthly fee per door, or one the client accepts.
4. Available and supported in the Philippines, with parts and installers in each city.
5. Owner and cleaner cards or codes, low-battery alerts, and a mechanical key override.
6. For units with face: a face reader whose face credentials can be **added and removed remotely with start and end times**, without anyone at the door.

### 7.4 Face recognition (planned, off until the legal steps are done)

- **How it works:** after payment, the guest who booked opts in on "My stay", reads the consent notice and takes a selfie. Homi passes it to the lock maker's cloud for that unit's lock only, valid for the stay's dates. At check-out (or cancellation) the face credential is deleted from the lock. Companions use the QR.
- **Homi stores no face images.** The selfie goes straight to the lock maker and is not kept in Homi's database or files. This keeps the PRD rule of no guest photos or IDs.
- **Never required.** A guest who says no, or whose face is not recognised, uses the QR.
- **Privacy law:** face data is **sensitive personal information** under the Data Privacy Act (RA 10173). Before it is switched on: a lawyer's opinion, a privacy notice and separate consent, a privacy impact assessment, a retention rule (deleted at check-out), NPC registration as applicable, and a check of where the lock maker stores the data. The NPC has warned hotels about guest IDs ([Philstar, Aug 2023](https://philstar.com/headlines/2023/08/06/2286615/businesses-taking-photos-clients-ids-endangers-data-npc)).
- **Still unconfirmed:** whether TTLock's public API can add a face remotely from a selfie, or only on the lock or through its app. **The sample lock must be a face model** so this is tested together with the QR and PIN (§10.2).
- **Setting:** `face_access_enabled` per branch and per unit, off by default.

## 8. Staff

| Who | Role | What they do in Homi |
|---|---|---|
| Support (answers the phone) | `supervisor`, per city, or admin/owner for all cities | **Help a guest** (§2.1), the support screen (arrivals today, not arrived, in-house, check-outs today, units still dirty at 1:30 PM, lock alerts, guest requests), moves to another unit with the guest's consent, damages not on the price list, Maintenance. Works from a phone or desktop browser. Takes **no cash**. |
| Cleaners | `housekeeper`, per city | As today (32–35, chat, duty switch), with **each unit's address and directions** on the task, the final check and damage list (§2, step 12), and guest requests while on duty. Their schedule and routes wait on the client (§10.2). |
| Owner / admin / back office | unchanged | Setup of cities, units, photos, rates, locks and the gateway; reports (§9); the units calendar. |

Remote approval from the supervisor's phone (on the "Later" list today) is needed, because nobody sits at a desk.

## 9. Tracking all 60 units

"Track it all" (client). What the owner gets:

| Screen | What it shows |
|---|---|
| **Units calendar** (new) | Every unit as a row, the next weeks as columns, each booking as a bar; filter by city. The one screen for "what is happening across all units". |
| **Daily report** per city | Money collected that day, by channel (§5.1); all cities together on the owner's view. |
| **Per-unit report** (new) | For any period: nights sold, occupancy %, average nightly rate, **earned** income (§5.2), damages charged and unpaid, number of cleanings, days in Maintenance. Sortable, so the best and worst units stand out. |
| **Dashboards and Stats** | As today, per city and for all cities, plus occupancy by unit and nights booked ahead. |
| **Online payouts** | Gateway payouts matched to payments, with fees. |
| **Expenses per unit** (later) | Electricity, condo dues, internet, repairs, giving **net income per unit**. Waiting on Gab's question to the client (§10.2). |

## 10. Decisions and open questions

### 10.1 Decided

| Topic | Decision |
|---|---|
| Where guests book | **Only on the Homi booking site** (client, via Gab, 17 Dec 2026). No Airbnb or other channel sync. |
| Ownership | All 60 units are the client's own; no owner statements or payouts to other owners. |
| Stay types | Overnight and multi-night only; `hourly_enabled` off. |
| Check-in, check-out, minimum nights | Defaults **2:00 PM, 12:00 NN, 1 night**, changeable per branch and per unit. |
| Guest help | **By phone**; staff verify name + last 4 digits of the mobile, then resend the link or give a temporary PIN (§2.1). |
| Days instead of shifts | One automatic 12:00 AM–12:00 AM shift per calendar day per branch, shown as the "Daily report" (§5.1) |
| Switching the mode | Allowed both ways at a clean boundary, owner PIN; to self-service only with no guests in-house (§5.4) |
| Payment method | One new `online` method plus its channel |
| Deposit and damages | No deposit; damages from a price list, paid online; unpaid damages flag the guest's mobile number |
| Extending | Whole nights, only if the unit is free; otherwise offer another free unit in the same city as a new booking (§3) |
| Overtime | QR stops 15 minutes after check-out; no automatic overtime charge (D5 kept) |
| Refunds and cancellations | **Parked**, to be discussed later |
| App or web | **Web pages for now** (Gab, 17 Dec 2026). A staff app (`homi-mobile`) can come later. |
| Roadmap | Phase 12 after phase 10's open items and phase 11; **12a may be done early** |

**Agreed by Gab (17 Dec 2026):**

1. **One branch per city**, holding all of that city's units (§1).
2. **No early check-in or late check-out** in the first version (§3).
3. **No automatic no-show**: a paid booking keeps its unit; "Not arrived" alert at 10:00 AM next day (§2, step 8).
4. **A guest is moved to another unit only with their consent** (§3).
5. **QR code as the main key** (Gab, 17 Dec 2026), **a keypad PIN as the backup, face recognition planned** as an option per unit (§7.4): face-capable locks, built behind a setting, switched on after the lawyer's opinion.
6. **The cloud server is the only writer** for these branches. GO_LIVE §11 plans a local server at the hotel; these units have no shared office or LAN, and the booking site and payment webhooks must be reachable from the internet at all times. The locks still open offline.
7. **TTLock-based locks with one gateway per unit**, after the sample test (§7.2).
8. **A building grouping**, so several units in the same condo share the building's address, directions and building rules, and cleaners see them as one stop. Optional per unit: a unit on its own has no building.

### 10.2 Still waiting on the client

1. **Electricity and other expenses per unit:** does he want them tracked (Gab is asking)?
2. **Cleaners' schedule:** his own cleaners travelling between units, or one per building; how many per city (Gab is asking)?
3. **The unit list:** which cities, how many units in each, which buildings, unit types, nightly rates, maximum guests, and photos.
4. **Condo rules:** do the buildings allow short stays, and do their guards need a guest list, an ID or advance notice? If so, Homi can send each building the day's arrivals.
5. **Who answers the support phone, and at what hours** (24 hours?), one number for all cities or one per city.
6. **Pricing:** one price all year, or weekend, holiday and peak-season prices? Discounts for longer stays?
7. **VAT and receipts:** is he VAT-registered (OD4)? Online receipts may need the TIN and registered name.
8. **Wi-Fi in every unit**, for the lock gateways.
9. **A sample lock and gateway** (TTLock-based, with a **QR scanner**, a keypad **and a face reader**). Blocks 12e and 12i.
12. **Face recognition:** confirm he wants it, and get a lawyer's opinion before it is switched on.
10. **A payment gateway business account** (PayMongo or another); sandbox access is enough to start 12c.
11. **Refunds and cancellations** (parked).

## 11. Build plan (phase 12, after v1.0.0)

Each step ends with the full check green (CLAUDE.md commands) and its tests listed. New screens get mockup frames first.

| Step | What | Done when |
|---|---|---|
| 12a | **Report safety first:** every payment-method list built from the enum; the "no method left out" test; readers default missing keys to 0. No behaviour change. | Full check green; old demo shift (Z-0629) unchanged figure for figure. |
| 12b | `operation_mode` and `shift_sessions.mode`; `ChangeOperationMode`; the 12:00 AM daily shift per branch, rolled over by the scheduler or the first transaction after midnight, with `CloseDay` right after; system user; "Daily report". | Two days in a row: consecutive Z numbers, chained grand total, forwarded lists match; 11:59 PM and 12:01 AM transactions on different days with the scheduler stopped; a branch switched both ways prints old reports unchanged. |
| 12c | `online` method + channel; gateway adapter (sandbox); signed webhook; `ConfirmOnlineBooking`; no-show skip for paid bookings. | A sandbox payment creates exactly one payment when the webhook arrives twice; a late payment on a taken unit is flagged and refunded; reconcile clean. |
| 12d | Unit listings (address, photos, directions, Wi-Fi, rules, minimum nights, times per unit); public booking site (city → dates → free units → pay); "My stay" (address, door QR, extend by nights, requests, check out). | A guest books two nights, pays in the sandbox, extends one night and checks out without staff. |
| 12e | TTLock adapter on the sample lock: booking QR, offline backup PIN, extend, revoke, unlock events; unlock check-in; timed check-out. | On the real sample lock the QR opens only during the paid nights, the first unlock checks the guest in, and the QR and PIN stop at check-out + 15 minutes. |
| 12f | Staff screens: support screen and Help a guest (§2.1); cleaners' tasks with addresses, final check and damage price list; move to another unit with consent; units calendar; lock alerts and approvals from the phone. | A guest with a dead phone gets a working temporary PIN after the last-4 check; a damage is charged and paid from "My stay"; a lock failure reaches support before arrival. |
| 12g | Per-unit report and `daily_unit_summaries` (earned by night); "Online payouts". Expenses per unit if the client wants them. | The per-unit report's earned total equals the collected total for stays fully inside the period; `CheckSummaries` covers the new table. |
| 12h | Scripted multi-day test for self-service branches; pilot on a few units in one city. | Reconcile, invariants and summaries clean for every pilot day. |
| 12i | Face recognition behind `face_access_enabled`: consent screen and selfie on "My stay", face credential issued and deleted through the lock adapter. | On the sample face lock: the face opens only during the paid nights and is deleted at check-out; no image is stored in Homi. Switched on for guests only after the lawyer's opinion. |

**Order matters:** 12a protects the existing reports before anything new touches them. 12e depends on the sample lock, so the client should buy it while 12a–12d are built. 12i can be built with 12e but is switched on only after the lawyer's opinion.

## 12. Parked from the hotel version

Designed with Gab for a self-service **hotel** (commit `5997d03`, §1–§1.3 and §8.1) and not needed for this client. Kept for a future hotel client:

- Hourly stays with a 60-minute turnover gap per room type, and moving the next guest to another room when a guest extends or leaves late.
- The guard role and the **Gate** screen; arrivals checked at the gate.
- Walk-ins by a lobby QR poster and the lobby kiosk.
- Food and amenities ordered from "My stay" and delivered by housekeepers.
- Help a guest in person by the guard, housekeeper or caretaker.

## 13. Docs and mockup to change before phase 12 code

Per CLAUDE.md, the mockup and docs change first, then the code. Once the plan is approved:

| File | What changes |
|---|---|
| PRD | §1 (rental units as a supported business), §5.2 and §5.3 (online booking, gateway and remote approval move in from "Later"), the FR2.17 exception for online shifts, new FRs for the booking site, "My stay", help by phone, extensions, final check, the units calendar and the per-unit report; D5 stays |
| TRD | §2 (gateway and lock cloud over Laravel's HTTP client), cash formulas for online shifts, the Daily report, availability by nights, earned-by-night spreading, §10 tests for every new action |
| DATABASE_SCHEMA | `branches.operation_mode`, `shift_sessions.mode`, payment `online` + `channel` + `gateway_ref`, `branch_mode_changes`, `buildings` (per branch: name, address, directions, rules), unit details on `rooms` (building, address, map, directions, Wi-Fi, rules, maximum guests, minimum nights and time overrides) and unit photos, `door_locks`, `access_credentials`, `access_events`, `gateway_settlements`, `daily_unit_summaries`, `face_access_enabled` on branches and rooms, flagged mobile numbers, damage price list, new approval actions, §4.7 totals keys, §4.12 online refunds, §8 lock order |
| APP_FLOW | booking, webhook, unlock check-in, not arrived, help by phone, extend, move to another unit, final check, timed check-out, mode switch, routes, state machines |
| SYSTEM_DESIGN | `DoorLockProvider` and gateway adapters, new actions, sequence diagrams for booking and the midnight rollover |
| GO_LIVE | the cloud server as the only writer for self-service branches; setting up a unit (lock, gateway, Wi-Fi, photos) |
| ROADMAP | phase 12 with steps 12a–12i |
| Mockup | **New:** booking site (city, dates, unit list, unit page, pay), My stay, support screen, Help a guest, units calendar, per-unit report, cleaner task with address and final check, damage list, unit setup with lock and building, face consent and selfie, Online payouts, mode switch in branch settings. **Changed:** 26, 37, 37b |
