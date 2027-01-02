# Rafi Shop V1 development log

## Implemented

- Flutter Android project using Flutter 3.47.7 and Dart 3.13.5 in the approved ruby, black, ivory and gold visual direction.
- Customer catalogue/search, cart, server-calculated checkout, order history/details, revision accept/decline, deposit reference submission, eligible refund request, profile and notification inbox.
- Phone/PIN account flow, profile creation trigger, promo preference RPC, Telegram verification challenge and webhook function. The live bot still needs owner credentials and deployment.
- Separate customer and private admin Android flavors. Admin sign-in is role-gated and cannot self-register. Admin workflows cover confirm/reject, revised terms, manual payment verification, refund transfer recording, delivery-state transitions, customer call logging, product editing/availability and category create/rename/reorder/show/hide.
- Supabase migrations 001–008 for schema/RLS/storage, transactional order operations, revision snapshots, deposit reconciliation, phone profiles, Telegram challenges, full verified-deposit refunds and admin call history.
- V1 excludes supplier/procurement features, automatic payment verification/transfers, Chapa and SMS reading.
- Added Firebase client integration, a notification queue and worker, scheduled promotional broadcasts with quiet hours and daily limits, and admin broadcast history.
- Added receipt and product photo uploads, category filtering, product details, the official logo, saved delivery addresses and map pin selection.
- Added sales summaries and editable revised unit prices. Migrations 009–012 are applied locally and pass schema lint.
- Added itemized order receipts, payment-not-found recording, admin order filters, profile editing, CSV report copying, price calculation and selected-price adjustments.
- Added per-product bulk-price tiers, variant products, optional own-stock editing and social link settings. Migrations 013–014 were applied locally. The local bulk-price calculation returned the expected result.
- Added optional product and category translations, social link visibility and ordering, linked promotional notifications with open counts, postal tracking and admin order details. Migrations 015–017 were applied locally.
- Added admin settings for the public shop phone and payment account instructions.
- Added category-wide margin application and shareable receipt images. Migration 018 records list-price snapshots for receipt savings.

## Validation

- Both customer and admin debug APKs built successfully with the latest source and sharing dependencies. Gradle memory and worker settings were reduced after an earlier Android resource timeout.
- The Windows build pins path_provider_foundation to avoid a native asset hook failure with spaces in the workspace path.
- `flutter test --no-pub`: passed the customer navigation and bulk-pricing tests with the latest changes.
- `flutter analyze --no-pub`: a completed earlier pass found no compile errors and 44 informational lints. The latest analyzer attempt stalled and was stopped.
- Supabase migrations 001–012 applied locally. `supabase db lint --local` reports no schema errors and two warnings for unused variables in `admin_confirm_order` and `admin_update_order_status`.
- Android builds use NDK 28.2.13676358 and CMake 3.22.1. Kotlin incremental compilation is disabled because plugin sources on C: and project sources on D: caused incremental-cache failures.
- The current build/config/auth checkpoint is committed and pushed to GitHub. No hosted Supabase migrations have been applied.

## Remaining V1 work

- Configure hosted Supabase Phone provider, Telegram bot token/webhook secret/bot URL, and Rafi's initial admin role; verify live customer/admin journeys.
- Configure Firebase and the scheduled notification worker for live delivery. Guest device broadcasts and notification open counts remain to be implemented.
- Configure Google Maps for visual pins. Coordinate entry works without a map key.
- Complete remaining interface translations.
- Add end-to-end backend/security tests for revision acceptance, deposit timing/refunds, RLS, stock idempotence and notification delivery.
- Configure release signing and separate Play Store tracks when the owner is ready to publish.
