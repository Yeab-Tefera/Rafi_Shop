# Rafi Shop V1

Android customer and private admin application backed by Supabase. Business rules and financial operations belong in PostgreSQL functions; Flutter must not calculate authoritative totals or verify payments.

## Local setup

1. Install Flutter 3.47 or later, Docker Desktop, and the Supabase CLI.
2. Copy `.env.example` to `.env.local` and fill in the Supabase project URL and publishable key.
3. From this folder, start the isolated local backend with `supabase start`. This project uses API/database/studio/mail ports 54331–54334 so it does not overlap the older Rafi Hypermarket stack.
4. Apply local migrations with `supabase db reset`, then run `flutter run --dart-define-from-file=.env.local`.
5. Check Flutter code with `flutter analyze` and `flutter test`.

Never place a Supabase secret/service-role key in `.env.local`, Flutter, or a mobile build. The publishable key is public by design; RLS policies protect customer data. The current hosted project connection file is ignored by Git.

## Backend

Supabase schema and local configuration are in `supabase/`. The current migration defines customer/admin role records, catalogue and order data, independent order/payment/refund states, revision acceptance, payment evidence storage, order audit history, and transactional RPC operations. The admin role must be assigned securely to Rafi after the schema is applied. Do not grant it from the customer app.

## Scope

V1 excludes supplier directories, sourcing allocations, procurement workflows, automatic payment verification, automatic refund transfers, Chapa, SMS reading, and driver tracking. Push notifications use Firebase Cloud Messaging; credentials and app registration still need to be configured before delivery can be tested.
