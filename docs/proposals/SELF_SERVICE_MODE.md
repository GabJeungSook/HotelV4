# Proposal — Self-service branch mode (no front desk)

| | |
|---|---|
| Status | **Draft for Gab, his boss and the client.** Nothing here is approved or built. |
| Date | 16 December 2026 |
| Asked by | Client meeting (via Gab): no front desk; guests book and pay online, then open the room door by QR code or face. |
| Already decided | Both hourly and overnight stays, as branch settings. Lock brand to be chosen by us. Client accepts gateway fees and lock costs. On site: guards, caretaker, housekeepers. |
| Changes | PRD §5.2 and §5.3 (online booking, payment gateway and remote approval move from "Later" into scope), TRD, DATABASE_SCHEMA, APP_FLOW, new mockup frames, ROADMAP phase 12. Per CLAUDE.md, the mockup and the docs change first, then the code. |

## 1. What the guest sees

1. On the hotel's booking page they pick a room type, hourly or overnight, the date and time, and see the exact price from the rate table.
2. They type their name and mobile number and pay by GCash, Maya, QR Ph or card through the payment gateway.
3. Once the gateway confirms the payment, they get a text and a link to their **"My stay" page**. It shows the booking code, the room number and a **QR code** that works only on that room's door, only for the time they paid for.
4. On arrival they scan the QR, or their face if they opted in, at the door. The first scan starts the stay. For hourly stays, the hours run from that scan, the same way a kiosk hold starts when the desk checks the guest in.
5. From "My stay" they can extend (and pay), order extras if the branch sells any, call the caretaker, and check out early.
6. When the time ends, the QR stops working, the stay is checked out, and the room goes into the housekeeping queue.

## 2. Rules that do not change

- The two ledgers stay append-only. `folio_lines` and `payments` are never edited, and a correction is a reversing row.
- **Every peso still belongs to a shift** (§3), and every money row records a person.
- There is still one open stay per room. An online booking takes its room through the same `stays_one_active_per_room` index, so the website, the caretaker and another guest can never get the same room.
- Prices still come from `PricingService` only. The booking page never sends a price.
- Reports still read the ledger through `ReportService`, and a closed shift is still frozen.

## 3. The shift problem, and the fix

Today a payment is refused when no shift is open (`CurrentShift::for` → `NoOpenShift`). In a self-service branch nobody opens a shift, so a booking paid at 3 AM would be refused. Every report, the Z number and the nightly reconcile all depend on the shift, so we keep shifts and make them run without a person:

| | Staffed branch (today) | Self-service branch |
|---|---|---|
| Who opens the shift | A front desk user (2) | The scheduler, at the start of each period in `shift_definitions` (for example one 24-hour shift starting at 12:00 PM) |
| Who records the money | The person signed on at that computer | A per-branch **system user** ("Online booking"), which cannot sign in. Caretaker actions record the caretaker. |
| Drawer, blind count, handover | Yes | **None.** The branch takes no cash: `expected_cash = 0`, `counted_cash = 0`, variance 0 |
| Close | The 4-step wizard (22–25) | `CloseOnlineShift` at the end of the period: forwarded stays, Z number, chained grand total and frozen `totals`, exactly as in DATABASE_SCHEMA §8.10, in the same transaction that opens the next shift |
| Z-report (37b) | Sales and cash column with the drawer | Same paper without the drawer block; the money section shows **collected online by channel** and **refunded online** |

New: `shift_sessions.mode ENUM('staffed','online')`. Today's rule that "the app never closes a shift by itself" (FR2.17) stays true for staffed branches and gets a written exception for online shifts, which have no drawer to count. **This needs Gab's approval.**

**Strictly cashless.** If the caretaker ever takes cash (for a drink, a lost item or an extension), that cash needs a drawer, a count and a person responsible, which brings back the front desk model. Recommendation: the self-service branch takes **no cash at all**. Extras and damages are paid online from "My stay", or by a QR Ph link the caretaker shows on their phone.

## 4. Why the reports won't break, and what has to change

These are the risks found in the code, and the fix for each:

| Risk | Where | Fix |
|---|---|---|
| Payment methods are listed by name, so a new method would silently be left out of the Z-report | `app/Services/ReportService.php:135` and `:288`, `app/Services/Reports/ZPaper.php:62` and `:273`, `ShiftReaders.php:238` | Build every method list from `PaymentMethod::cases()`. Add a **test that fails the build if any method is missing** from `totals`, the Z paper, the summaries or the CSV. Do this first, before anything else (phase 12a). |
| Closed shifts have frozen `totals` JSON with fixed keys, which has no `online` key | DATABASE_SCHEMA §4.7 | Readers treat a missing key as 0. Invariant 6 (recompute equals frozen) must not flag old shifts; this gets its own test. |
| `refund` and `deposit_refund` are cash only (`payments` CHECK constraints) | DATABASE_SCHEMA §4.12 | Allow `method = 'online'` on refunds. A refund is written when the gateway **confirms** it, not when it is requested. |
| Drawer lines on the papers would show ₱0 or rows that mean nothing | 37, 37b, 26 | Each paper takes `mode` from the frozen totals and leaves the drawer block out for online shifts. |
| Check-ins and check-outs happen without a person | stays, guest roll-forward | Door-scan check-in and timed check-out are ordinary `CheckInGuest`/`CheckOutGuest` calls by the system user, so the guest roll-forward still balances. |
| Gateway fees and payouts | — | Fees are **not sales and not ledger rows**: a sale of ₱1,000 is ₱1,000. Payouts are matched in a separate `gateway_settlements` table and shown on a new "Online payouts" report. They never change a shift's figures. |

The safety nets stay on and also cover this mode: nightly reconcile, the 8 invariants, `CheckSummaries`, and the Z paper's own "does not add up" check. **Release gate:** the scripted multi-day test in PRD §11.2 item 6, run for a self-service branch. It covers online bookings (hourly and overnight), extensions, an early check-out, a refund, a no-show, a failed payment and a door-scan check-in, and must end with reconcile, invariants and summaries all clean.

## 5. Payments (payment gateway)

- **New method:** `payments.method = 'online'`, plus `payments.channel` (`gcash`, `maya`, `qrph`, `card`) so reports can still split by how guests paid. `gateway_ref` is unique, so a webhook that arrives twice cannot record a payment twice.
- **Flow:** the booking takes the room as a **pending hold**, which is the kiosk `held` state with a payment deadline (for example 15 minutes). The gateway checkout opens. The **gateway webhook** (not the browser) confirms the payment, and a new `ConfirmOnlineBooking` action writes the stay, its room line and the payment on the online shift. An unpaid hold expires through the existing `ExpireKioskHolds` job.
- **Payment arrives after the hold expired:** if the room is still free, the booking is completed. If not, the money is refunded automatically and the case appears on the attention list (49).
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
6. Face recognition is optional and on top of the QR, not instead of it.

**First candidate: locks built on the TTLock platform** (sold under many brands, including hotel models). TTLock has an open platform with a cloud API that PMS systems already integrate with ([TTLock integrations via Seam](https://www.seam.co/smartlocks/ttlock_hotel)). Its help pages describe face data enrolled on the lock or pushed through the gateway ([TTLock smart devices](https://eurentingdoc.ttlock.com/en/%E6%99%BA%E8%83%BD%E8%AE%BE%E5%A4%87.html)). **Still unconfirmed:** whether the public API can create QR or face credentials, or only passcodes and cards. Before the client buys locks for every room, **buy one sample lock and one gateway** and prove issue → scan → revoke → event against the real API.

## 7. Face recognition and privacy

- Under the Data Privacy Act (RA 10173), face data is **sensitive personal information**. We would need explicit, separate consent, a privacy notice, a privacy impact assessment, a retention limit and registration with the NPC as applicable. The NPC has already warned hotels about how they handle guest IDs ([Philstar, Aug 2023](https://philstar.com/headlines/2023/08/06/2286615/businesses-taking-photos-clients-ids-endangers-data-npc)), and House bills on facial recognition require express consent ([HB 6313](https://docs.congress.hrep.online/legisdocs/basic_19/HB06313.pdf)). **The client should get a lawyer's opinion before switching face recognition on.**
- **Homi itself stores no face images.** This keeps the PRD rule of no guest photos or IDs. The selfie goes straight to the lock maker's system, is used only on that guest's door, and is deleted at check-out.
- A guest who refuses face recognition still gets in by QR. Face recognition can never be required.

## 8. Staff in a self-service branch

| Who | Role | What they do in Homi |
|---|---|---|
| Caretaker | `supervisor` (or a new `caretaker` role with fewer rights) | Sees the room board, live arrivals and departures, and door and lock alerts. Opens a door remotely for a guest with a dead phone. Approves refunds, transfers and cancellations by PIN. Moves a room to Maintenance. Records damages as charges for online payment. Takes **no cash.** |
| Guard | none, or read-only | Optional: a list of today's arrivals (names only) to check people at the gate. |
| Housekeepers | `housekeeper` | Unchanged (32–35, chat). Rooms enter the queue at check-out as today. |
| Admin / owner / back office | unchanged | Setup, reports, dashboards. New: lock setup per room, the gateway settings, and the "Online payouts" report. |

Remote approval from the supervisor's own phone (on the "Later" list today) becomes needed here, because the caretaker is not at a desk.

## 9. Open questions for the client and Gab

1. **Server:** the booking page and payment webhooks must be reachable from the internet. GO_LIVE §11 plans a local server as the only writer, behind a cloud proxy. For a self-service branch, a dropped hotel internet connection would stop new bookings. Do we make the **cloud server the writer** for this client? The locks still work offline, so guests can still get in.
2. **Overtime:** when a guest stays past their time, does the door just stop opening and the caretaker handles it, or do we charge overtime automatically? Decision D5 rejected automatic overtime charges for staffed hotels.
3. **Deposits and damages:** there's no key deposit without a key. Are damages charged afterwards by payment link, or by a card pre-authorisation (which not every gateway supports in the Philippines)?
4. **Guest identity and minors:** does the city or the hotel need ID checks for short-time stays? If yes, who does them: the guard at the gate, or an ID upload (which needs the same privacy care as faces)?
5. **Walk-ins with no booking:** turned away, or do they book on their phone in the lobby (or on a lobby kiosk)?
6. **Cancellation and refund policy:** full refund until when, and are gateway fees refunded?
7. **VAT:** is the client VAT-registered (OD4)? Online receipts may need the TIN and registered name.

## 10. Build plan (phase 12, after v1.0.0)

Each step ends with the full check green (CLAUDE.md commands) and its tests listed. New screens get mockup frames first.

| Step | What | Done when |
|---|---|---|
| 12a | **Report safety first:** every payment-method list built from the enum; the "no method left out" test; readers default missing keys to 0. No behaviour change. | Full check green, old demo shift (Z-0629) unchanged figure for figure. |
| 12b | Branch `operation_mode`; online shifts opened and closed by the scheduler; system user; Z paper and shift report without the drawer block. | Two automatic shifts in a row: consecutive Z numbers, chained grand total, forwarded lists match. |
| 12c | Payment method `online` + channel; gateway adapter (sandbox); webhook endpoint with signature check; `ConfirmOnlineBooking`; online refunds. | A sandbox payment creates exactly one payment even when the webhook is sent twice; a refund reverses it; reconcile is clean. |
| 12d | Public booking page with live availability (extends the welcome page 59), and the "My stay" page (extend, check out early, call the caretaker). | A guest books, pays in the sandbox, extends, and checks out without staff. |
| 12e | Lock adapter for the chosen brand on the sample lock; credential issue, extend, revoke; unlock events start the stay; automatic check-out. | On the real sample lock: the QR opens only during the paid period, the first scan checks the guest in, and the QR stops at check-out. |
| 12f | Caretaker screens: live board, lock alerts, remote unlock, approvals from the phone. "Online payouts" report. | The caretaker handles a dead phone, a lock failure and a refund from their phone. |
| 12g | Optional face recognition behind its own branch setting, with the consent screen. | Only after the lawyer's opinion and the client's go-ahead. |
| 12h | Scripted multi-day test for a self-service branch; pilot on one floor with the caretaker watching. | Reconcile, invariants and summaries clean for every pilot day. |

**Order matters:** 12a protects the existing reports before anything new touches them. 12e depends on the lock brand, so the client should buy the sample lock while 12a–12d are being built.
