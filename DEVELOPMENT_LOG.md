# Rafi Shop V1 development log

## 2026-12-21

- Initialized the Android Flutter project (`rafi_shop`) using Flutter 3.47.7 and Dart 3.13.5.
- Added the Supabase Flutter client and local ignored `.env.local` settings for the existing project URL and publishable key. No secret key is included.
- Read the final implementation rules and SAD. Extracted and reviewed the complete 9-page technical implementation PDF. Followed the Flutter/Supabase/PostgreSQL/RLS/RPC architecture; excluded supplier directory and procurement parts that conflict with final rules.
- Replaced Flutter counter demo with a branded customer shell for home, product discovery/search, cart, order list, and account sign-in.
- Added an initial Supabase migration with core tables, RLS, storage policies, order checkout RPC, revision records and decisions, and refund/rejection functions. The SQL parses as 85 PostgreSQL statements.
- `flutter analyze` passed before adding checkout. A subsequent analyzer run is still active. A widget smoke test passed before checkout was added; later test runs stalled at test loading and were interrupted.
- `supabase db lint` could not connect to local Postgres on port 54322; the local Supabase stack is not running. Supabase CLI reports Docker is needed for local lint/start.
- Android debug build was blocked by Gradle build-logic lock owned by PID 14424. A retry is in progress.

## Follow-up work

- Changed the local Supabase ports to 54331–54334 so they do not collide with the older Hypermarket containers.
- Added database RPCs for server-calculated order submission, current-revision customer acceptance, admin order confirmation with transactional own-stock reservation, delivery-state transitions, manual payment verification with the actual transaction timestamp, customer deposit submission, customer refund-window checks, Rafi rejection refund obligations, and recording a refund as paid only after destination/reference are entered.
- Added a guarded Admin tab for authorized role holders with pending order confirm/reject, submitted-deposit verification, and refund transfer recording.
- Added local setup instructions and `.env.example`; ignored local Supabase work folders and `.env.local`.
- PostgreSQL parser currently accepts 102 statements in the migration. Docker named-pipe endpoints available to this shell are absent even though Docker Desktop is running in the user’s VS Code session; local Supabase startup remains unverified.
- Latest widget test and analyzer reruns are not yet confirmed; both stalled during tool startup in this environment. Re-run after a usable Flutter/terminal session is available.

## Remaining work

- Complete and review transactional backend operations, including stock reservation/release, manual payment verification timestamps, refund payment recording, call/order status history, broadcasts, and notification delivery.
- Add the Admin App and complete customer workflows (phone/Telegram account verification, checkout/payment evidence, revisions, order cancellation/refund, receipts, delivery).
- Apply the reviewed migration to the hosted Supabase project and validate RLS and workflows there.
- Resolve Gradle lock and obtain a successful Android build, analyzer run, and test suite.
- Add FCM server integration and admin/customer notification preferences.
