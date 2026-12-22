# MHU — Wallet + Dispatch Super App (Flutter)

Flutter mobile app for MHU: a wallet covering airtime, data, TV subscriptions,
electricity bills, peer-to-peer transfers, USD virtual cards, extra ID
verification, eSIM data packages, flight booking, plus a delivery/dispatch
marketplace (customer, rider, and business/bulk-delivery flows) and in-app
chat. Built with Riverpod, go_router, and Supabase (auth, database, edge
functions).

This app shares its Supabase backend (project `hkgbmcatbsdviasmrube`) with a
separate React/TypeScript web app in a sibling project. Anywhere the two apps
overlap (registration/login, wallet transfers, VTU purchases, virtual cards,
identity verification, eSIM, flights), this app is kept in sync with
whatever the web app does against that shared backend, since they read/write
the same tables and call the same edge functions. **The Payvessel edge
functions are deployed ONCE from the web app project and used by both apps
— see the web app's own README.md for the full deploy steps/secrets; this
README only describes how this app's screens use them.**

## 1. Run it locally

```bash
flutter pub get
cp .env.example .env   # fill in Supabase / Mapbox values
flutter run
```

## 2. Auth — BVN-gated, email + password (matches the web app)

Registration and login work exactly like the web app's:
- `register_screen.dart` collects first/last name, email, phone, BVN, and
  password, then calls the shared `payvessel-verify-bvn` Edge Function
  *before* creating any account — if the name/phone don't match the BVN
  record, signup is declined. The BVN record's own returned name/phone are
  used to populate the account (not what was typed), so it matches the
  government record exactly.
- Account creation itself is plain Supabase Auth (`auth.signUp`), which
  sends its own "Confirm signup" email with a link — no SMS OTP, no
  Termii/Smsala. `check_email_screen.dart` is the "check your inbox, resend
  if needed" screen shown while that's pending.
- `login_screen.dart` is plain email + password (`signInWithPassword`), with
  an optional biometric quick-login layered on top for returning sessions.
- The earlier phone-OTP-based flow (`otp_screen.dart`, `email_auth_screen.dart`,
  and the unused Firebase-auth repository/provider chain underneath them)
  has been removed, along with the leftover Firebase project config
  (`.firebaserc`, `firebase.json`, `functions/`) and the stray top-level
  `src/` folder mixed in from the sibling React project.

## 3. Wallet funding, transfers, virtual cards, identity verification, eSIM, flights — Payvessel

All of this app's money-movement and Payvessel-backed features mirror the
web app's screens exactly, calling the same shared edge functions (full
design reasoning lives in each edge function's header comment, in the web
app project's `supabase/functions/`):

- **Fund wallet** (`fund_wallet_screen.dart`) — shows a permanent NGN
  virtual account (`payvessel-create-account`/`payvessel_accounts`), created
  once using the user's BVN. Replaces the old Monnify checkout-WebView flow.
- **Send money** (`send_money_screen.dart`) — "Transfer to MHU user" uses the
  `transfer_funds` RPC; "Transfer to bank" calls `payvessel-payout`.
- **Virtual Cards** (`virtual_card_screen.dart`, under Wallet's quick
  actions) — create a USD Visa/Mastercard card (full KYC + ID photo via
  `image_picker`), fund/withdraw against the user's own NGN wallet,
  freeze/unfreeze, terminate, view transactions. Calls `payvessel-cards`.
  Card numbers/CVVs are fetched live only when the user taps "reveal", never
  stored on-device.
- **Identity Verification** (`identity_verification_screen.dart`, under
  Account settings) — verify NIN, driver's license, voter's card, or
  international passport. Calls `payvessel-identity`. A small NGN fee is
  charged per check (Payvessel bills our business wallet even on a "not
  found" result).
- **eSIM** (`esim_screen.dart`, under Services) — browse destinations/data
  packages and buy an eSIM. Calls `payvessel-esim`.
- **Flight booking** (`flight_booking_screen.dart`, under Services) —
  search one-way, round-trip, or multi-city (up to 5 legs), choose a cabin
  class, get a locked-in quote, and book multiple passengers
  (adults/children/infants, each with their own details form). Calls
  `payvessel-flight`.

`xpresswallet-create-wallet` / `xpresswallet-webhook` / `monnify-payment`
were earlier, now-unused funding integrations — their `index.ts` files have
been replaced with deprecation stubs (410 response) rather than deleted,
since this tool can't delete files from a connected folder. Same for
`apply-xpresswallet.sh`. Delete them by hand, and run
`supabase functions delete <name>` against the live project, if you want
them fully gone.

## 4. VTU (airtime/data/TV/electricity) — shared with the web app

`buy_airtime_screen.dart` and friends call the same `vtpass-purchase` Edge
Function the web app uses (deployed on the shared Supabase project), with
the `pay` / `merchant-verify` / `service-variations` actions.

## 5. Dispatch — request, accept, and track a delivery in real time

Deploy: run `supabase/dispatch_schema.sql` in the Supabase SQL editor
against the shared project (read the warning at the top of that file
before running its Row Level Security section — it can change existing
access behavior on `dispatches`/`riders`, not just add to it). Everything
here is additive on top of the real, already-live `dispatches`/`riders`
tables; see that file's header comment for exactly which columns already
existed vs. were added.

- **Booking** (`book_dispatch_screen.dart` → `price_calculator_screen.dart`)
  — geocodes both addresses via Mapbox for a real distance-based price,
  then creates a `pending` row via `DispatchService.createDispatch` (real
  pickup/dropoff coordinates are now persisted — the old version silently
  dropped the dropoff coordinates and mis-used the `rider_lat`/`rider_lng`
  columns for the pickup point instead).
- **Going online** (`rider_dashboard_screen.dart`) — the online/offline
  toggle now persists via the `set_rider_online` RPC, which upserts the
  rider's own row so the very first toggle doesn't need a pre-existing one.
- **Accepting** (`delivery_request_screen.dart`) — riders see a live list of
  pending requests (replaces the old single hardcoded request with a fake
  15s countdown) and race to accept; `accept_dispatch()` makes the claim
  atomic in Postgres, so if two riders tap Accept on the same request only
  one wins and the other gets a friendly "no longer available" message.
- **Tracking** (`live_tracking_screen.dart`) — both the customer and the
  assigned rider land here and watch the same dispatch row over realtime
  (no more Timer-based fake movement or hardcoded destination coordinates).
  The rider can advance the status (picked up → delivered); the customer
  can cancel while it's still pending/assigned.
- **Rider GPS push** — while the signed-in user is the assigned rider and
  the delivery is `assigned`/`in_transit`, `live_tracking_screen.dart` asks
  for location permission (`geolocator`, added for this) and streams the
  device's real position into `riders.current_lat/current_lng` via
  `DispatchService.updateMyLocation` (every ~25m of movement), so the
  customer's map marker moves for real. Location permissions are already
  declared for both platforms (`AndroidManifest.xml` had them from Mapbox
  already; `NSLocationWhenInUseUsageDescription` was added to `Info.plist`
  for this). Run `flutter pub get` after pulling this change. Not yet
  tested on a physical device/simulator — if the rider declines the
  permission prompt, tracking just silently stays static rather than
  erroring, so double-check the prompt actually appears on both platforms.
- **Role gating** (`app_router.dart`'s `_dispatchRoleGuard`) — `/rider*` and
  `/business*` routes now redirect to `/profile` unless the signed-in user
  has actually onboarded into that role: a `riders` row existing (for
  rider routes) or `users.business_name` being set (for business routes).
  Deliberately does NOT check `users.user_type` — that column is only ever
  written by the legacy, unused `verify-otp` function, so it's not a
  reliable signal. `profile_screen.dart`'s "Become a Rider" (creates an
  offline `riders` row via `set_rider_online`) and "Switch to Business"
  (prompts for a business name, saves it) menu items are what actually
  onboard a user into each role before navigating — the guard should never
  fire during ordinary use, only for direct/deep-link navigation.

## 6. Known gaps / punch list

- **Only one git commit exists** ("initial commit"). Everything since is
  uncommitted locally — commit early and often.

## 7. Project structure

```
lib/
  core/               Colors, sizes, strings, theme, error/network helpers
  config/routes/       go_router route table (app_routes.dart, app_router.dart)
  features/
    auth/               Register/login/check-email, profile, security settings,
                         identity verification (identity_verification_screen.dart)
    wallet/             Wallet home, send/receive money, fund wallet, virtual cards
    services/           Airtime/data/TV/electricity, eSIM, flight booking
    dispatch/           Book delivery, price calculator, live tracking (real, see section 5)
    rider/              Rider dashboard (online/offline persists), delivery requests (live list)
    business/           Business dashboard, bulk delivery, invoices
    chat/               In-app chat (Supabase realtime)
    home/               Home dashboard (UI only so far)
  shared/
    services/           auth_preferences_service, profile_service, mapbox_directions_service,
                         payvessel_service, virtual_card_service, identity_verification_service,
                         esim_service, flight_service, dispatch_service
    widgets/             Buttons, text fields, etc.
supabase/
  schema.sql            STALE -- see the deprecation note at its top, do not run
  dispatch_schema.sql   The real dispatch feature schema/RPCs -- see section 5
  functions/            Edge functions actually used by THIS app's own supabase/functions
                         folder are limited to send-otp/verify-otp (legacy, unused) and
                         deprecated stubs (xpresswallet-*, monnify-payment) -- the real
                         Payvessel functions live in the web app project's
                         supabase/functions/ and are shared via the same Supabase project.
```
