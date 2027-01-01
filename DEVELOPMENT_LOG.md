# Rafi Shop V1 development log

## Implemented

- Flutter Android project using Flutter 3.47.7 and Dart 3.13.5, in the approved ruby, black, ivory and gold visual direction.
- Customer catalogue/search, cart, server-calculated checkout, order list/details, revision accept/decline, deposit reference submission, eligible refund request, profile and notification inbox.
- Phone/PIN account flow with a Supabase profile trigger; Telegram contact verification challenge and webhook implementation. The bot still needs its owner credentials and webhook deployment.
- Role-gated admin screens for order confirm/reject, revised-term proposals, manual deposit verification, recording refunds paid, product editing/availability, and category create/rename/reorder/show/hide.
- Supabase migrations `001`–`007` for core schema/RLS/storage, order operations, accepted revision snapshots, deposit reconciliation, phone profiles, Telegram challenges and full verified-deposit refunds.
- Excluded supplier/procurement workflows, automatic payment verification/transfers, Chapa and SMS reading.

## Validation

- `flutter test --no-pub`: passed after current phone/PIN and Telegram challenge UI changes.
- `flutter analyze --no-pub`: completed once with no compile errors and 44 informational lints; a later analyzer run stalled and was stopped.
- `supabase migration up`: migrations `001`–`007` applied to the local Docker database.
- `supabase db lint --local`: no schema errors; two warnings remain for unused PL/pgSQL variables in `admin_confirm_order` and `admin_update_order_status`.
- Android debug build reached Gradle configuration but failed because NDK 28.2.13676358 is only partially installed. The command-line SDK manager could not reach Android's package repository. The owner is installing it through Android Studio SDK Manager.
- Telegram webhook is not deployed or tested against a live bot. Hosted Supabase migrations are not applied. The latest implementation checkpoint is committed locally; GitHub push attempts have stalled.

## Remaining V1 work

- Finish Android build after the NDK installation.
- Configure hosted Supabase Phone provider, Telegram bot token/webhook secret/bot URL, and Rafi's initial admin role; validate real customer/admin journeys against the hosted project.
- Add Firebase Cloud Messaging token registration/delivery, broadcast scheduling/history, per-user daily promotional limits and quiet-hours enforcement. The current inbox reads database notifications only.
- Complete payment screenshot/image upload, saved addresses/map pin, customer-call history, receipts, admin filters, and documented dashboard/reports/settings.
- Confirm whether the approved deployment needs a separately installable private Admin App or a role-gated admin experience within the Android app; the current implementation uses the latter.
- Add end-to-end backend/security tests for revised order acceptance, deposit timing/refunds, RLS, stock idempotence and notification delivery.