import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const botToken = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const webhookSecret = Deno.env.get("TELEGRAM_WEBHOOK_SECRET") ?? "";
const admin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  { auth: { persistSession: false, autoRefreshToken: false } },
);

type TelegramMessage = {
  text?: string;
  chat: { id: number };
  from?: { id: number };
  contact?: { phone_number: string; user_id?: number };
};

function normalizePhone(input: string): string {
  const digits = input.replace(/\D/g, "");
  if (digits.startsWith("251")) return `+${digits}`;
  if (digits.startsWith("0")) return `+251${digits.slice(1)}`;
  return `+${digits}`;
}

async function sendMessage(chatId: number, text: string, requestContact = false) {
  await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      chat_id: chatId,
      text,
      ...(requestContact
        ? { reply_markup: { keyboard: [[{ text: "Share my phone number", request_contact: true }]], one_time_keyboard: true, resize_keyboard: true } }
        : { reply_markup: { remove_keyboard: true } }),
    }),
  });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  if (!botToken || !webhookSecret || request.headers.get("x-telegram-bot-api-secret-token") !== webhookSecret) {
    return new Response("Unauthorized", { status: 401 });
  }
  let message: TelegramMessage | undefined;
  try { message = (await request.json()).message as TelegramMessage | undefined; }
  catch { return new Response("Bad request", { status: 400 }); }
  if (!message?.chat?.id) return new Response("OK");

  if (message.text?.startsWith("/start ")) {
    const token = message.text.slice(7).trim();
    const { data: challenge } = await admin.from("phone_verification_challenges")
      .select("id,user_id").eq("token", token).is("consumed_at", null)
      .gt("expires_at", new Date().toISOString()).maybeSingle();
    if (!challenge) {
      await sendMessage(message.chat.id, "That verification link has expired. Return to Rafi Shop and try again.");
      return new Response("OK");
    }
    await admin.from("phone_verification_challenges").update({ telegram_chat_id: message.chat.id }).eq("id", challenge.id);
    await sendMessage(message.chat.id, "To verify the phone number on your Rafi Shop account, share your own Telegram contact below.", true);
    return new Response("OK");
  }

  if (message.contact && message.from) {
    const { data: challenge } = await admin.from("phone_verification_challenges")
      .select("id,user_id").eq("telegram_chat_id", message.chat.id)
      .is("consumed_at", null).gt("expires_at", new Date().toISOString())
      .order("created_at", { ascending: false }).limit(1).maybeSingle();
    if (!challenge || message.contact.user_id !== message.from.id) {
      await sendMessage(message.chat.id, "Please use the Share my phone number button from your own Telegram account.");
      return new Response("OK");
    }
    const { data: profile } = await admin.from("profiles").select("phone").eq("id", challenge.user_id).maybeSingle();
    if (!profile || normalizePhone(message.contact.phone_number) !== normalizePhone(profile.phone)) {
      await sendMessage(message.chat.id, "The shared number does not match your Rafi Shop account. Check the number in the app and try again.");
      return new Response("OK");
    }
    const now = new Date().toISOString();
    await admin.from("profiles").update({ phone_verified: true }).eq("id", challenge.user_id);
    await admin.from("phone_verification_challenges").update({ consumed_at: now }).eq("id", challenge.id);
    await sendMessage(message.chat.id, "Your Rafi Shop phone number is verified. You can return to the app.");
  }
  return new Response("OK");
});
