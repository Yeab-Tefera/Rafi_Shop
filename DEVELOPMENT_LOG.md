# Rafi Shop V1 development log

## Implemented in this workspace

- Flutter Android project using Flutter 3.47.7 and Dart 3.13.5, branded in the approved ruby, black, ivory and gold direction.
- Customer catalogue, search, cart, server-calculated checkout, order list/details, revised-term acceptance/decline, deposit reference submission, eligible refund request, account profile and notification inbox.
- Phone/PIN authentication UI, local profile creation trigger, promotional preference RPC, and Telegram contact verification challenge flow. A Telegram webhook Edge Function is present; it still needs the owner’s bot token, webhook secret, public bot URL and deployment.
- Role-gated admin screens for order confirm/reject, revised-term proposals, manual deposit verification, recording refunds as paid, product availability/editing, and category create/rename/reorder/show/hide.
- Supabase migrations 001–006 for core tables, RLS, storage policies, transactional order operations, revision snapshots, deposit reconciliation, profiles and Telegram verification. The local Docker Supabase stack is isolated on ports 54331–54334.
- No supplier/procurement workflows, automatic payment verification, automatic transfers, Chapa or SMS-reading features.

## Validation

- `flutter test --no-pub`: passed after the current customer authentication and Telegram challenge UI changes.
- `flutter analyze --no-pub`: an earlier completed pass found no compile errors but reported 44 informational lints; the latest analyzer attempt stalled and was stopped.
- `supabase migration up`: migrations 001–006 applied to the local database.
- `supabase db lint --local`: no schema errors. It reports two existing warnings for unused PL/pgSQL variables in `admin_confirm_order` and `admin_update_order_status`.
- Android debug build reached Gradle configuration but failed because NDK 28.2.13676358 is only partially present. The command-line SDK manager could not reach Android’s package repository.
- The Telegram Edge Function has not been deployed or exercised against a real bot. Hosted Supabase migrations have not been applied.

## Remaining V1 work

- Finish the Android build after the required NDK is installed through Android Studio’s SDK Manager.
- Configure hosted Supabase phone auth, Telegram bot secrets/webhook, and the initial admin role; validate real customer/admin journeys against the hosted project.
- Add Firebase Cloud Messaging registration and delivery, broadcast scheduling/history, daily promotional limits and quiet-hours enforcement. The in-app notification inbox currently reads database notifications only.
- Complete image upload/evidence screenshots, saved delivery addresses/map pin, customer/order contact-call history, order receipts, admin filters and documented reports/settings.
- Confirm whether the approved deployment requires a separately installable private Admin App or a role-gated admin experience within the Android app; the current code uses the latter.
- Add and run end-to-end backend/security tests for revision acceptance, deposit timing/refunds, role enforcement, stock idempotence and notification delivery.