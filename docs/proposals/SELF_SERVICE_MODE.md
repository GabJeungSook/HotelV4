# Proposal — Self-service branch mode (no front desk)

| | |
|---|---|
| Status | **Gab's decisions complete (17 Dec 2026); waiting on the client and Gab's boss** (§9.2) and the sample lock test. Nothing is built. |
| Date | 16 December 2026 (updated 17 December 2026: daily shift, switching the mode, the guest journey, gate and help-a-guest, turnover and extensions, Gab's answers to the open questions, code-check corrections) |
| Asked by | Client meeting (via Gab): no front desk; guests book and pay online, then open the room door by QR code or face. |
| Already decided | Both hourly and overnight stays, as branch settings. Lock brand to be chosen by us. Client accepts gateway fees and lock costs. On site: guards, caretaker, housekeepers. |
| Changes | PRD §5.2 and §5.3 (online booking, payment gateway and remote approval move from "Later" into scope), TRD, DATABASE_SCHEMA, APP_FLOW, new mockup frames, ROADMAP phase 12. Per CLAUDE.md, the mockup and the docs change first, then the code. |

## 1. The guest journey

Worked out with Gab on 17 Dec 2026. Every decision is listed in §9.1; what still waits on the client is in §9.2.

1. **Book.** On their phone, the guest picks hourly or overnight, the date and the start time. The page shows **only the times that are open**; taken times are greyed out, so the guest never picks a time and is then told it is unavailable. Availability counts stays in the room, future bookings, rooms in Maintenance and the **turnover gap** after every check-out (§1.3).
2. **Choose a room.** The guest picks a floor and room, or lets the system pick (the existing `RoomRotation`). A chosen room is a **preference, not a guarantee** (decided 17 Dec 2026): the booking terms say the guest gets that room, or one of the same type, if needed (§1.3). The price follows the room chosen, including floor and room rate overrides. If the chosen room goes out of service before arrival, the system moves the booking to another room of the same type, moves its door access and notifies the guest.
3. **Pay.** The room is held for 15 minutes while the guest pays by GCash, Maya, QR Ph or card. The booking exists only once the gateway confirms the payment. If the hold runs out unpaid, the room goes back on sale.
4. **Face (optional).** After payment, the guest may enrol their face for the door (§7). The QR always works; face recognition is never required. Companions get in with the **shared QR**; face recognition is only for the guest who booked (decided).
5. **QR and "My stay".** The guest gets an SMS with a link to their "My stay" page: booking code, floor and room number, simple directions, and the door QR.
6. **Arrive at the gate.** The guard checks the guest in at the gate (§8.1): scans their QR, or finds them in today's arrivals by name or booking code. This records **"arrived at gate"**; it is not the check-in.
7. **First door scan = check-in.** The first QR or face scan at the room door checks the guest in, recorded as an ordinary check-in by the system user. The paid time starts at **the booked time or when the room is ready, whichever is later** (decided): a guest who arrives late loses their own time, but a guest kept waiting by a late check-out loses nothing (§1.3). The QR starts working a short time before the start (for example 15 minutes) only if the room is already clean and free. A guest who never scans is a **no-show 1 hour after the booked start for hourly stays and 3 hours after for overnight stays** (decided), and the room is released. What is refunded to a no-show is parked with refunds (§5).
8. **In and out freely.** The QR, face or temporary PIN opens the door as often as needed for the whole paid period.
9. **During the stay, from "My stay":** order food and amenities (existing POS and stock, paid online at once), extend (§1.3; price from the rate table; door access extended automatically), and send a request to staff (towels, help, a problem with the room). Orders and requests go to the housekeeper on duty, or to the caretaker when nobody is on duty (existing chat, desk alerts and duty switch). The **housekeeper on duty delivers** food and amenities, or the caretaker when nobody is on duty (decided).
10. **No deposit.** There is no key, so there is no key deposit (**decided**). Unpaid damages are covered by **flagging the guest's mobile number** so they cannot book again until they pay; the guard can also stop them at the gate (decided).
11. **Time is up.** The guest is reminded before the end (for example 30 and 10 minutes before) with an Extend button, and housekeeping is notified at the end. **Overtime** (decided): at the end time the door stops letting the guest back in; after a 15-minute grace the housekeeper knocks; there is **no automatic overtime charge** (D5 is kept). The guest can still extend from "My stay" if the room is free.
12. **Check-out and final check.** The guest taps "Check out", or the time ends. Door access stops and the room becomes **Inspecting**. The housekeeper's first step in that room is the final check. A damage is picked from a **damage price list** (a price is never typed; anything not on the list needs the caretaker's approval) and appears on the guest's "My stay" with a Pay button and an SMS. Paid: the stay closes balanced. Unpaid: the stay closes with the balance owing and goes on the attention list (49); and the guest's mobile number is flagged (step 10).
13. **Clean and back on sale.** The housekeeper cleans and finishes as today; `RoomStatusService` sets the room Available, and it appears on the booking page again.

### 1.3 Turnover and extensions (17 Dec 2026)

**The turnover gap.** A room is never sold right at another guest's check-out time. Every check-out reserves a **turnover gap = grace + cleaning time** (decided: **15 minutes grace + 45 minutes cleaning = 60 minutes**, set **per room type** with a branch default). A room is free for a booking from T1 to T2 only if no stay or booking overlaps **T1 − gap to T2 + gap** and the room is not in Maintenance. The same rule decides new bookings, extensions and moves.

```
Guest A  2:00 PM ──────── 5:00 PM | grace | cleaning |
                                                     6:00 PM ──── Guest B
```

**When guest A wants to extend into guest B's booking.** B booked first, so B's booking always wins. When A asks for more time, the system tries, in order:

1. **It fits:** A pays and the stay is extended.
2. **Move B (automatic).** If B has not arrived at the gate, B's start is **more than 2 hours away** (decided), and another clean room of the same type is free for B's whole booking plus the gap, the system moves B's booking there with its QR, PIN and face access, texts B the new room, and A extends in place. Allowed because a chosen room is a preference (§1, step 2).
3. **Offer A a room change** (decided: allowed). If another room is free for the extra hours, A sees "This room is booked after 5:00 PM. You can continue in room 305 until 8:00 PM." The door access moves to the new room, housekeeping is told to clean both, and a different room type is charged its difference the same way as a transfer today (`transfer_difference`).
4. **Nothing fits:** A is told plainly how much can still be added in this room and why ("The hotel is fully booked after 5:00 PM"), and can take that.

**Avoiding the complaint.** "My stay" shows **"Latest you can stay in this room today: 5:00 PM"** from check-in. The end-of-stay reminders say so too ("This room is booked later today — extend now to keep it"). When the room already has a booking right after, the booking page says "This room cannot be extended after 5:00 PM" so the guest can pick another room.

**When guest A does not leave on time.** A's door stops letting A back in at the end time, and A is handled by the overtime rule (§1, step 11). For B:

1. At A's end time + grace, if B's room will not be ready, the system **moves B** to another clean room of the same type with B's access, and texts B. If no room of the same type is free, it **moves B to a better room type at no extra charge** (decided), logged.
2. If no room is free, **B's paid time starts when B's door first works**, not at the booked time, so B loses nothing. "My stay" shows "Your room will be ready at about 6:25 PM" and the caretaker is alerted. The caretaker **may give extra free time, up to the minutes B waited** (decided), logged.
3. If B's later end now runs into the next booking C, C is checked the same way (moved first, delayed only if nothing is free), so one late guest cannot silently shorten everyone after them.

### 1.1 Walk-ins (decided 17 Dec 2026)

- A **printed QR poster in the lobby** opens the same booking page with "Now" already selected. The walk-in books and pays on their own phone and gets their room and door QR on the spot. The lobby kiosk (59) may show the same page; it is optional.
- A walk-in with **no phone or no e-wallet (cash only) is turned away**. The branch takes no cash (§3).

### 1.2 Dead phone or lost QR (decided 17 Dec 2026)

1. The guest goes to the **guard, a housekeeper or the caretaker**.
2. The staff member opens **"Help a guest"** on their phone and finds the stay by room number. It shows only the guest's name, the stay times and whether the stay is still valid.
3. The guest gives their name **and the last 4 digits of the mobile number they booked with**. Name and room alone are not enough.
4. The staff member taps **"Give PIN"**. The lock gets a **temporary 6-digit PIN**, valid only until the stay ends, which the guest types on the lock's keypad for the rest of the stay, with no phone needed.
5. Every PIN given is recorded with who gave it, when, for which stay and why, the same way PIN approvals are recorded today. A wrong last-4 is recorded too, and several wrong tries on one stay alert the caretaker.

## 2. Rules that do not change

- The two ledgers stay append-only. `folio_lines` and `payments` are never edited, and a correction is a reversing row.
- **Every peso still belongs to a shift** (§3), and every money row records a person.
- There is still one open stay per room. An online booking takes its room through the same `stays_one_active_per_room` index, so the website, the caretaker and another guest can never get the same room.
- Prices still come from `PricingService` only. The booking page never sends a price.
- Reports still read the ledger through `ReportService`, and a closed shift is still frozen.

## 3. The shift problem, and the fix: one automatic shift per calendar day

Today a payment is refused when no shift is open (`CurrentShift::for` → `NoOpenShift`). In a self-service branch nobody opens a shift, so a booking paid at 3 AM would be refused.

**What Gab wants (17 Dec 2026):** a self-service branch has no shifts as far as anyone can see. Every transaction belongs to its **calendar day** in Asia/Manila: a transaction recorded at 11:59 PM belongs to that day, and one recorded at 12:01 AM belongs to the next day.

**How we build it: keep a shift underneath, one per day.** Dropping the shift entirely was considered and rejected. `shift_session_id` is NOT NULL on `folio_lines`, `payments`, `pos_orders` and `cash_movements`, about 46 files in `app/` use it, and the Z number, chained grand total, frozen `totals`, forwarded stays, nightly reconcile, the 8 invariants and the summary tables are all keyed on it. Without it every report would need a second "group by date" path, a second way to freeze a closed day (golden rule 7) and a second way to carry unpaid stays across midnight. Two ways of counting money is the exact risk this proposal must avoid. A shift row per day gives the same result at no cost (365 rows a year) and no new paths.

A self-service branch has **one shift definition: 12:00 AM to 12:00 AM, 24 hours**. The day and the shift are the same thing: `shift_sessions.business_date` is the calendar day, and `shift_sessions_period_unique` (branch, date, definition) already allows only one per day.

| | Staffed branch (today) | Self-service branch |
|---|---|---|
| Period | The branch's `shift_definitions` (for example 6 AM–2 PM, 2 PM–10 PM, 10 PM–6 AM) | One fixed period per calendar day, 12:00 AM–12:00 AM Asia/Manila. Admin cannot add other periods while the branch is self-service. |
| Who opens the shift | A front desk user (2) | The scheduler, at 12:00 AM |
| Who records the money | The person signed on at that computer | A per-branch **system user** ("Online booking"), which cannot sign in. Caretaker actions record the caretaker. |
| Drawer, blind count, handover | Yes | **None.** The branch takes no cash: `expected_cash = 0`, `counted_cash = 0`, variance 0 |
| Close | The 4-step wizard (22–25) | `CloseOnlineShift` at 12:00 AM: forwarded stays, Z number, chained grand total and frozen `totals`, exactly as in DATABASE_SCHEMA §8.10, **in the same transaction that opens the next day's shift**, so no transaction can fall between two days |
| What people see | "Shift", Z-report (37b) | The word "shift" is hidden. Screens and papers say **"Daily report"** for that date. The paper is the Z-report without the drawer block; the money section shows **collected online by channel** and **refunded online**. |
| Day close (38b) | Back office runs `CloseDay` once every shift of the day is closed | The scheduler runs `CloseDay` right after `CloseOnlineShift`, because the day has only one shift. |

**Which day a transaction belongs to.** The day it is **recorded** in Homi, by `Clock`, inside the transaction, the same rule as today. A guest who pays at 11:59:58 PM but whose gateway webhook arrives at 12:00:03 AM is recorded on the next day. The gateway's own paid time is stored on the payment for information and for matching payouts, but never decides the day. A closed day is never reopened.

**If the scheduler misses midnight.** The day must still change at exactly 12:00 AM, so the scheduler is not the only thing that can roll it over. For an online shift, `CurrentShift` checks inside the transaction whether the open shift's day has already ended. If it has, it runs `CloseOnlineShift` and opens today's shift first, in the same transaction, then records the new transaction on today. Whichever comes first after midnight, the scheduler or the first transaction of the day, does the rollover; the shift lock makes sure it happens only once. So a late or stopped scheduler never puts a 12:01 AM transaction on the previous day. The four-hour lock of FR2.17 does **not** apply to online shifts, because the gateway has already taken the guest's money and a refused webhook would lose it. If the rollover itself fails, the webhook is retried by the gateway, and the attention list (49) and the owner are alerted. Tests cover: a rollover done by the scheduler, a rollover done by the first webhook of the day, both at the same moment (exactly one new day), and a day with no transactions at all (the scheduler still closes it with a ₱0 Z-report so the Z numbers stay consecutive).

New: `shift_sessions.mode ENUM('staffed','online')`. Today's rule that "the app never closes a shift by itself" (FR2.17) stays true for staffed branches and gets a written exception for online shifts, which have no drawer to count and close at midnight. **Approved in principle by Gab on 17 Dec 2026** (the daily shift); the FR2.17 wording goes into the PRD with the rest of phase 12.

**Strictly cashless.** If the caretaker ever takes cash (for a drink, a lost item or an extension), that cash needs a drawer, a count and a person responsible, which brings back the front desk model. Recommendation: the self-service branch takes **no cash at all**. Extras and damages are paid online from "My stay", or by a QR Ph link the caretaker shows on their phone.

### 3.1 Setting the mode and switching it later

New: `branches.operation_mode ENUM('staffed','self_service')`. The mode is also stamped on every shift (`shift_sessions.mode`), so **history never changes meaning**: an old shift keeps the mode it ran in, its frozen `totals` say whether it had a drawer, and its Z-report prints exactly as before. A switch only affects shifts opened after it. Nothing is converted or recalculated. A calendar day that has shifts of both kinds still closes normally (38b); staffed shifts show the drawer block and online shifts do not.

The mode is **not permanent**. Locking it forever would force a new branch if the client's self-service experiment fails, splitting the history and restarting the stay and Z numbering.

- **While the branch is "Setting up"** (no data yet): the owner picks the mode freely.
- **Once the branch is Active:** only the owner can switch, by PIN (new approval action `change_operation_mode`), recorded in the audit log and in a `branch_mode_changes` row (who, when, from, to). A new action `ChangeOperationMode` does it, with a test for each refusal below. It follows the existing pattern in `SetBranchStatus`, which already refuses while a shift is open.

**Staffed → self-service** is refused until:

1. the open shift is closed through the normal wizard (22–25);
2. the drawer is empty: the last count's cash has been handed to the owner or remitted, because an online shift has no drawer to carry it;
3. no cash key deposit is held, because nobody will be there to hand it back;
4. no in-house stay has an unpaid balance and **no in-house guests at all** at the moment of the switch (decided: simplest and safest);
5. every sellable room has a working door lock, the gateway is set up and tested, and the system user exists.

The branch's shift definitions are replaced by the single 12:00 AM daily period, and the scheduler opens the first online shift for today.

**Self-service → staffed** is refused until:

1. today's online shift has been closed by `CloseOnlineShift` (the switch runs it);
2. at least one front desk user exists and the staffed shift definitions are set.

The next shift is then opened by a person with an opening cash count, as today. Guests already inside keep their QR until check-out, because the locks stay on the doors. Paid online bookings for later dates stay valid and the desk honours them; their refunds still go through the gateway, so the gateway settings are kept.

**Mixing both modes in one day** (staffed by day, self-service by night) is out of scope. Because the mode is stored per shift, it can be added later without changing old data.

**Mockup:** the branch settings screen gets the mode switch, a checklist showing what still blocks the switch, and a confirm step with the PIN.

## 4. Why the reports won't break, and what has to change

These are the risks found in the code, and the fix for each:

| Risk | Where | Fix |
|---|---|---|
| Payment methods are listed by name, so a new method would silently be left out of the Z-report | Reports: `app/Services/ReportService.php:135` and `:288`, `Reports/ZPaper.php:62` and `:273`, `Reports/ShiftReaders.php:238`, `Reports/DayReaders.php:257` and `:271`, CSV in `Queries/ReportScreenQuery.php:451`. Frozen `totals`: `payments_by_method` and `exceptions.cash_refunds` keys. Database: the `method` ENUMs on `payments` and `daily_payment_summaries`, and `payments_ref_chk`. Validation: about 10 form requests with `in:cash,gcash,card,deposit` and `StayLedger.php:447`. Vue: `SalesOverview`, `DashboardBreakdown`, `Stats/Index`, `Owner/Summary`, `Reports/Shift.vue`. | Build every method list from `PaymentMethod::cases()`. Add a **test that fails the build if any method is missing** from `totals`, the Z paper, the day report, the summaries, the dashboards or the CSV. Do this first, before anything else (phase 12a). |
| Closed shifts have frozen `totals` JSON with fixed keys, which has no `online` key | DATABASE_SCHEMA §4.7 | Readers treat a missing key as 0. Invariant 6 (recompute equals frozen) must not flag old shifts; this gets its own test. |
| `refund` and `deposit_refund` are cash only (a documented rule and code in `CheckOutGuest`, not a database CHECK constraint) | DATABASE_SCHEMA §4.12 | Allow `method = 'online'` on refunds. A refund is written when the gateway **confirms** it, not when it is requested. |
| Drawer lines on the papers would show ₱0 or rows that mean nothing | 37, 37b, 26 | Each paper takes `mode` from the frozen totals and leaves the drawer block out for online shifts. |
| Check-ins and check-outs happen without a person | stays, guest roll-forward | Door-scan check-in and timed check-out are ordinary `CheckInGuest`/`CheckOutGuest` calls by the system user, so the guest roll-forward still balances. |
| Gateway fees and payouts | — | Fees are **not sales and not ledger rows**: a sale of ₱1,000 is ₱1,000. Payouts are matched in a separate `gateway_settlements` table and shown on a new "Online payouts" report. They never change a shift's figures. |

The safety nets stay on and also cover this mode: nightly reconcile, the 8 invariants, `CheckSummaries`, and the Z paper's own "does not add up" check. **Release gate:** the scripted multi-day test in PRD §11.2 item 6, run for a self-service branch. It covers online bookings (hourly and overnight), extensions, an early check-out, a refund, a no-show, a failed payment and a door-scan check-in, and must end with reconcile, invariants and summaries all clean.

## 5. Payments (payment gateway)

- **New method:** `payments.method = 'online'`, plus `payments.channel` (`gcash`, `maya`, `qrph`, `card`) so reports can still split by how guests paid. `gateway_ref` is unique, so a webhook that arrives twice cannot record a payment twice.
- **Method (decided):** one new `online` method; the channel is recorded beside it, so reports show online money as one line and can split it by channel.
- **Bookings for later dates** use the existing reservations module (`ReserveRoom`), not a kiosk hold: a future booking is not an active stay, so `stays_one_active_per_room` cannot protect it. Availability (§1.3) checks reservations as well as stays, and the reservation becomes a stay at the first door scan.
- **Flow:** the booking takes the room as a **pending hold**, which is the kiosk `held` state with a payment deadline (for example 15 minutes). The gateway checkout opens. The **gateway webhook** (not the browser) confirms the payment, and a new `ConfirmOnlineBooking` action writes the stay, its room line and the payment on the online shift. An unpaid hold expires through the existing `homi:expire-kiosk-holds` job (every minute). Today holds also expire when staff load a page (`ExpireDueHolds` middleware); with no front desk the scheduled job is the only thing expiring them, so a stopped scheduler is alerted.
- **Payment arrives after the hold expired:** if the room is still free, the booking is completed. If not, the money is refunded automatically and the case appears on the attention list (49).
- **Refunds are parked** (Gab, 17 Dec 2026): the refund process, cancellation policy and online refunds are to be discussed later. Everything in this proposal about refunds is a placeholder until then.
- **Gateway choice:** PayMongo is the obvious first candidate (GCash, Maya, QR Ph, cards and webhooks), with Xendit or Maya Business as alternatives. Fees are roughly 1.5–3.5% depending on channel ([PayMongo pricing](https://paymongo.com/pricing), [developer fees page](https://developers.paymongo.com/docs/fees-and-rates)); confirm current rates when signing up. The hotel needs a registered business account with the gateway.
- **Dependencies:** TRD §2 allows no new package without a line in its table. The gateway is called over plain HTTP with Laravel's HTTP client, so no SDK package is needed.

## 6. Door locks

### 6.1 Integration design

- One interface, `DoorLockProvider`, with methods to issue, extend and revoke a credential and to read unlock events. Each lock brand gets its own adapter. If the client ever changes brand, only the adapter changes.
- New tables: `door_locks` (room, provider, device id, gateway hub, battery and online status), `access_credentials` (stay, room, kind `qr`/`passcode`/`face`, valid from and until, revoked at) and `access_events` (each unlock, from the lock's webhook or by polling).
- Calls to the lock maker's cloud are **never inside the money transaction**. They run as a queued job after the booking commits, with retries. A credential that cannot be issued shows on the attention list (49) and alerts the caretaker.
- **Validity:** from the booking's arrival time (minus a grace period) until `expected_checkout_at` (plus a short grace period). Extending updates it; a transfer moves it to the new room's lock; check-out and cancellation revoke it.
- **Offline:** the lock must check a QR or passcode **on the lock itself**, so a guest still gets in when the internet is down. This is a hard requirement for the lock brand.

### 6.2 Choosing the lock brand: criteria

1. A documented open API or cloud API that can create, change and revoke **time-limited** QR codes or passcodes remotely, and report unlock events.
2. It works offline (credentials are checked on the lock).
3. A gateway or hub for remote control, at a known price, with **no mandatory monthly fee per door**, or one the client accepts.
4. Available and supported in the Philippines, with spare parts and an installer.
5. Hotel features: master and caretaker cards, low-battery alerts, and a mechanical key override for emergencies.
6. **A keypad that accepts time-limited PINs issued through the API** (for the dead-phone case, §1.2). Required.
7. Face recognition is optional and on top of the QR, not instead of it.

**First candidate: locks built on the TTLock platform** (sold under many brands, including hotel models). TTLock has an open platform with a cloud API that PMS systems already integrate with ([TTLock integrations via Seam](https://www.seam.co/smartlocks/ttlock_hotel)). Its help pages describe face data enrolled on the lock or pushed through the gateway ([TTLock smart devices](https://eurentingdoc.ttlock.com/en/%E6%99%BA%E8%83%BD%E8%AE%BE%E5%A4%87.html)). **Still unconfirmed:** whether the public API can create QR or face credentials, or only passcodes and cards. Before the client buys locks for every room, **buy one sample lock and one gateway** and prove issue → scan → revoke → event against the real API.

## 7. Face recognition and privacy

- Under the Data Privacy Act (RA 10173), face data is **sensitive personal information**. We would need explicit, separate consent, a privacy notice, a privacy impact assessment, a retention limit and registration with the NPC as applicable. The NPC has already warned hotels about how they handle guest IDs ([Philstar, Aug 2023](https://philstar.com/headlines/2023/08/06/2286615/businesses-taking-photos-clients-ids-endangers-data-npc)), and House bills on facial recognition require express consent ([HB 6313](https://docs.congress.hrep.online/legisdocs/basic_19/HB06313.pdf)). **The client should get a lawyer's opinion before switching face recognition on.**
- **Homi itself stores no face images.** This keeps the PRD rule of no guest photos or IDs. The selfie goes straight to the lock maker's system, is used only on that guest's door, and is deleted at check-out.
- A guest who refuses face recognition still gets in by QR. Face recognition can never be required.

## 8. Staff in a self-service branch

| Who | Role | What they do in Homi |
|---|---|---|
| Caretaker | `supervisor` (or a new `caretaker` role with fewer rights) | Sees the room board, live arrivals and departures, and door and lock alerts. Helps a guest with a dead phone (§1.2). Receives orders and requests when no housekeeper is on duty. Approves damages not on the price list, transfers and cancellations by PIN. Moves a room to Maintenance. Takes **no cash.** |
| Guard | new `guard` role, phone only | The **Gate** screen (§8.1) and **Help a guest** (§1.2). No money, no settings, no reports. |
| Housekeepers | `housekeeper` | As today (32–35, chat, duty switch), plus: orders and guest requests while on duty, the **final check** before cleaning with damages from the price list (§1, step 12), and **Help a guest** (§1.2). |
| Admin / owner / back office | unchanged | Setup, reports, dashboards. New: lock setup per room, the gateway settings, and the "Online payouts" report. |

Remote approval from the supervisor's own phone (on the "Later" list today) becomes needed here, because the caretaker is not at a desk.

### 8.1 The guard's Gate screen (decided 17 Dec 2026)

- **Scan:** the guard scans the guest's QR. The screen shows ✅ name, room and stay times, or ❌ "Not valid today" with the reason.
- **Search:** for a guest without their phone, the guard searches **today's arrivals only** by name or booking code. Past guests are never listed.
- A gate check records **"arrived at gate"** on the stay. It does **not** check the guest in; the first door scan does (§1, step 7), so a guest checked at the gate who then leaves is not charged as checked in.
- From a found stay the guard can go straight to **Give PIN** (§1.2).
- The gate is also where ID or age checks would happen, if the city requires them (§9.2).

## 9. Decisions and open questions

### 9.1 Decided by Gab (17 Dec 2026)

| Topic | Decision |
|---|---|
| Days instead of shifts | One automatic 12:00 AM–12:00 AM shift per calendar day, shown as the "Daily report" (§3) |
| Switching the mode | Allowed both ways at a clean boundary, owner PIN; to self-service only with **no in-house guests** (§3.1) |
| Payment method | One new `online` method plus its channel (§5) |
| Walk-ins | Lobby QR poster; cash-only walk-ins are turned away (§1.1) |
| Dead phone / lost QR | Guard, housekeeper or caretaker checks name + last 4 digits of the mobile, then gives a temporary door PIN (§1.2) |
| Room choice | A preference, not a guarantee (§1, step 2) |
| Extending into the next booking | Move the next guest if their start is more than 2 hours away; otherwise offer a room change; otherwise say what is still possible (§1.3) |
| Turnover gap | 15 min grace + 45 min cleaning = 60 min, per room type with a branch default (§1.3) |
| Late check-out | Move the next guest; a free upgrade if no same type is free; if nothing is free, their time starts when the room is ready and the caretaker may give back the minutes they waited (§1.3) |
| When paid time starts | The booked time or when the room is ready, whichever is later (§1, step 7) |
| No-show | 1 hour after the booked start (hourly), 3 hours (overnight) |
| Overtime | Door stops letting the guest back in at the end time; housekeeper knocks after 15 minutes; no automatic charge, D5 kept (§1, step 11) |
| Deposit and damages | No deposit; unpaid damages flag the guest's mobile number; the guard can stop them at the gate (§1, steps 10 and 12) |
| Companions | Shared QR; face only for the guest who booked |
| Food and amenities | Delivered by the housekeeper on duty, or the caretaker when nobody is on duty |
| Refunds and cancellations | **Parked**, to be discussed later |
| Roadmap | Phase 12 keeps its place after phase 10's open items and phase 11, but **12a (report safety) may be done early**, since it changes nothing on screen |

### 9.2 Still waiting on the client or Gab's boss

1. **Server:** the booking page and payment webhooks must be reachable from the internet. GO_LIVE §11 plans a local server as the only writer. For this client a dropped hotel internet connection would stop new bookings, so the recommendation is the **cloud server as the writer**. The locks still work offline, so guests can still get in.
2. **ID and age checks:** does the city require them for short-time stays? If yes, the guard does them at the gate.
3. **VAT:** is the client VAT-registered (OD4)? Online receipts may need the TIN and registered name.
4. **Face recognition:** do they want it, and will they get a lawyer's opinion first? Without it, face stays off and the QR and PIN are enough.
5. **Branch details:** rooms and floors, room types, hourly and overnight rates, and whether the branch sells food.
6. **Sample lock and gateway hub** (a TTLock-based hotel lock with a keypad), to prove issue → scan → revoke → PIN on the real API (§6.2). Blocks 12e.
7. **Payment gateway business account** (PayMongo or another); sandbox access is enough to start 12c.
8. **Refunds and cancellations** (parked by Gab).

## 10. Build plan (phase 12, after v1.0.0)

Each step ends with the full check green (CLAUDE.md commands) and its tests listed. New screens get mockup frames first.

| Step | What | Done when |
|---|---|---|
| 12a | **Report safety first:** every payment-method list built from the enum; the "no method left out" test; readers default missing keys to 0. No behaviour change. | Full check green, old demo shift (Z-0629) unchanged figure for figure. |
| 12b | Branch `operation_mode` and `shift_sessions.mode`; `ChangeOperationMode` with its checks (§3.1); the 12:00 AM daily shift opened and closed by the scheduler or by the first transaction after midnight, with `CloseDay` right after; system user; "Daily report" (Z paper without the drawer block). | Two days in a row: consecutive Z numbers, chained grand total, forwarded lists match; an 11:59 PM and a 12:01 AM transaction land on different days with the scheduler stopped; a branch switched both ways prints its old reports unchanged. |
| 12c | Payment method `online` + channel; gateway adapter (sandbox); webhook endpoint with signature check; `ConfirmOnlineBooking`; online refunds. | A sandbox payment creates exactly one payment even when the webhook is sent twice; a refund reverses it; reconcile is clean. |
| 12d | Public booking page showing only open times, room choice or automatic pick, and the lobby poster link (§1, §1.1); the "My stay" page (directions, orders, extend, requests to staff, check out). | A guest books, pays in the sandbox, orders, extends, and checks out without staff. |
| 12e | Lock adapter for the chosen brand on the sample lock; credential issue (QR and temporary PIN), extend, revoke; unlock events start the stay; automatic check-out. | On the real sample lock: the QR and a temporary PIN open only during the paid period, the first scan checks the guest in, and both stop at check-out. |
| 12f | Staff phone screens: the `guard` role and Gate screen (§8.1); Help a guest with temporary PINs for guard, housekeeper and caretaker (§1.2); the Inspecting step and damage price list (§1, step 12); caretaker board, lock alerts and approvals from the phone. "Online payouts" report. | A guard checks an arrival by scan and by search; a guest with a dead phone gets a PIN that works until check-out; a damage is charged and paid from "My stay"; a lock failure reaches the caretaker. |
| 12g | Optional face recognition behind its own branch setting, with the consent screen. | Only after the lawyer's opinion and the client's go-ahead. |
| 12h | Scripted multi-day test for a self-service branch; pilot on one floor with the caretaker watching. | Reconcile, invariants and summaries clean for every pilot day. |

**Order matters:** 12a protects the existing reports before anything new touches them. 12e depends on the lock brand, so the client should buy the sample lock while 12a–12d are being built.

## 11. Docs and mockup to change before phase 12 code

Per CLAUDE.md, the mockup and docs change first, then the code. Once the plan is approved:

| File | What changes |
|---|---|
| PRD | §5.2 and §5.3 (online booking, gateway and remote approval move in from "Later"), the FR2.17 exception for online shifts, new FRs for the guest journey, gate, help-a-guest, turnover and extensions; D5 stays |
| TRD | §2 (gateway and lock cloud over Laravel's HTTP client, no SDK), cash formulas for online shifts, the Daily report, the availability rule, §10 tests for every new action |
| DATABASE_SCHEMA | `branches.operation_mode`, `shift_sessions.mode`, payment `online` + `channel` + `gateway_ref`, `branch_mode_changes`, `door_locks`, `access_credentials`, `access_events`, `gateway_settlements`, gate arrivals, flagged mobile numbers, damage price list, turnover gap per room type, the `guard` role, new approval actions, §4.7 totals keys, §4.12 online refunds, §8 lock order |
| APP_FLOW | booking, webhook, door-scan check-in, gate, help-a-guest, extend and move, late check-out, inspecting, automatic check-out, mode switch, routes, state machines |
| SYSTEM_DESIGN | `DoorLockProvider` and gateway adapters, new actions, sequence diagrams for booking and the midnight rollover |
| GO_LIVE | cloud server as writer for a self-service branch (if decided), the lobby poster |
| ROADMAP | phase 12 with steps 12a–12h |
| Mockup | **New:** booking page, My stay, Gate, Help a guest, caretaker board, lock alerts, Inspecting and damage list, Online payouts, face consent, mode switch in branch settings. **Changed:** 26, 37, 37b, 59 |
