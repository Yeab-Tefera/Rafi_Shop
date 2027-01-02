# Rafi Shop V1

Android customer and private admin application backed by Supabase. Business rules and financial operations belong in PostgreSQL functions; Flutter must not calculate authoritative totals or verify payments.

## Local setup

1. Install Flutter 3.47 or later, Docker Desktop, and the Supabase CLI.
2. Copy `.env.example` to `.env.local` and fill in the Supabase project URL and publishable key.
3. From this folder, start the isolated local backend with `supabase start`. This project uses API/database/studio/mail ports 54331–54334 so it does not overlap the older Rafi Hypermarket stack.
4. Apply pending local migrations with `supabase migration up`, then run the customer app with `flutter run --flavor customer --dart-define-from-file=.env.local`.
5. Check Flutter code with `flutter analyze` and `flutter test`.

Never place a Supabase secret/service-role key in `.env.local`, Flutter, or a mobile build. The publishable key is public by design; RLS policies protect customer data. The current hosted project connection file is ignored by Git.

## Backend

Supabase schema and local configuration are in `supabase/`. Migrations define customer/admin role records, phone/PIN identity profiles, catalogue and order data, independent order/payment/refund states, accepted revision snapshots, payment evidence storage, order audit history, and transactional RPC operations. The admin role must be assigned securely to Rafi after the schema is applied. Do not grant it from the customer app.

## Scope

V1 excludes supplier directories, sourcing allocations, procurement workflows, automatic payment verification, automatic refund transfers, Chapa, SMS reading, and driver tracking. The account UI uses phone and PIN; Telegram phone verification is available when `TELEGRAM_BOT_URL` is configured. Push delivery still requires Firebase project setup and credentials.

## Telegram phone verification

`supabase/functions/telegram-webhook/` receives Telegram contact shares. Deploy it with `supabase functions deploy telegram-webhook --no-verify-jwt`, then set `TELEGRAM_BOT_TOKEN` and a random `TELEGRAM_WEBHOOK_SECRET` as Supabase function secrets. Register Telegram's webhook URL with that secret token. Set the public bot link in `.env.local` as `TELEGRAM_BOT_URL=https://t.me/<bot_username>`. The user-facing build must never contain the bot token or service-role key.

Phone/password sign-in uses the customer phone number and 4–6 digit PIN (Supabase Auth stores the credential hash). Phone confirmation stays off because V1 uses Telegram verification and still permits unverified customers who Rafi can confirm by call. On the hosted project, enable the Phone provider without an SMS confirmation provider. Assign the first admin role only from Supabase SQL Editor after Rafi has registered; never from the app.

## Android applications

The same Flutter/Supabase backend builds two separate Android apps. Build the customer APK with `flutter build apk --debug --flavor customer --dart-define-from-file=.env.local`. Build the private admin APK with `flutter build apk --debug --flavor admin --dart-define=ADMIN_BUILD=true --dart-define-from-file=.env.local`. The admin app only shows the admin sign-in and requires an account with the server-assigned `admin` role.

## Push notifications and maps

The apps read Firebase Android settings from the build environment file. Register both Android package IDs in the same Firebase project and use the matching `FIREBASE_ANDROID_APP_ID` for each flavor. The other settings are `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID` and `FIREBASE_SENDER_ID`.

The `send-push-notification` Supabase function processes queued notifications and due broadcasts. Configure `FCM_SERVICE_ACCOUNT_JSON` and `PUSH_WEBHOOK_SECRET` as function secrets, deploy the function, and arrange a recurring authenticated invocation using the project's scheduler. Delivery and scheduled broadcasts require this worker to be running. The current implementation registers signed-in devices.

For the map picker, set `maps.apiKey` in the ignored `android/local.properties` and `MAPS_CONFIGURED=true` in the local build environment file. Without a configured map, the app accepts coordinates and written delivery instructions.
