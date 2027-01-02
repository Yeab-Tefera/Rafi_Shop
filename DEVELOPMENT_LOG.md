# Rafi Shop V1 development log

## Implemented

- Flutter Android project using Flutter 3.47.7 and Dart 3.13.5 in the approved ruby, black, ivory and gold visual direction.
- Customer catalogue/search, cart, server-calculated checkout, order history/details, revision accept/decline, deposit reference submission, eligible refund request, profile and notification inbox.
- Phone/PIN account flow, profile creation trigger, promo preference RPC, Telegram verification challenge and webhook function. The live bot still needs owner credentials and deployment.
- Separate customer and private admin Android flavors. Admin sign-in is role-gated and cannot self-register. Admin workflows cover confirm/reject, revised terms, manual payment verification, refund transfer recording, delivery-state transitions, customer call logging, product editing/availability and category create/rename/reorder/show/hide.
- Supabase migrations 001–008 for schema/RLS/storage, transactional order operations, revision snapshots, deposit reconciliation, phone profiles, Telegram challenges, full verified-deposit refunds and admin call history.
- V1 excludes supplier/procurement features, automatic payment verification/transfers, Chapa and SMS reading.

## Validation

- Current customer debug APK built successfully: `build/app/outputs/flutter-apk/app-customer-debug.apk`.
- Current admin debug APK built successfully: `build/app/outputs/flutter-apk/app-admin-debug.apk`.
- `flutter test --no-pub`: passed after the customer/admin flavor and call-history changes.
- `flutter analyze --no-pub`: a completed earlier pass found no compile errors and 44 informational lints. The latest analyzer attempt stalled and was stopped.
- Supabase migrations 001–008 applied locally. `supabase db lint --local` reports no schema errors and two warnings for unused variables in `admin_confirm_order` and `admin_update_order_status`.
- Android builds use NDK 28.2.13676358 and CMake 3.22.1. Kotlin incremental compilation is disabled because plugin sources on C: and project sources on D: caused incremental-cache failures.
- The current build/config/auth checkpoint is committed and pushed to GitHub. No hosted Supabase migrations have been applied.

## Remaining V1 work

- Configure hosted Supabase Phone provider, Telegram bot token/webhook secret/bot URL, and Rafi's initial admin role; verify live customer/admin journeys.
- Add Firebase Cloud Messaging token registration/delivery, broadcast templates/scheduling/history, per-user daily promotional limits and quiet-hours enforcement. The current notification inbox reads database notifications only.
- Complete payment screenshot/image upload, saved addresses/map pin, customer-call history, receipts, admin search/filter, and documented reports/settings.
- Add end-to-end backend/security tests for revision acceptance, deposit timing/refunds, RLS, stock idempotence and notification delivery.
- Configure release signing and separate Play Store tracks when the owner is ready to publish.
