import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const webhookSecret = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
const serviceAccountRaw = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON") ?? "";
const admin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  { auth: { persistSession: false, autoRefreshToken: false } },
);

function b64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function encodeText(value: string): string {
  return b64url(new TextEncoder().encode(value));
}

async function accessToken(account: { client_email: string; private_key: string }): Promise<string> {
  const pem = account.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const raw = Uint8Array.from(atob(pem), (char) => char.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", raw, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const header = encodeText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = encodeText(JSON.stringify({
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const unsigned = `${header}.${claims}`;
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const assertion = `${unsigned}.${b64url(new Uint8Array(signature))}`;
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!response.ok) throw new Error(`Google OAuth failed (${response.status})`);
  return (await response.json()).access_token as string;
}

async function sendNotification(notification: Record<string, unknown>, account: { project_id: string; client_email: string; private_key: string }, bearer: string): Promise<boolean> {
  const { data: tokens, error } = await admin.from("device_tokens")
    .select("id,token").eq("user_id", notification.user_id).is("disabled_at", null);
  if (error) throw error;
  if (!tokens?.length) return true;
  const results = await Promise.all(tokens.map(async (device) => {
    const response = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: "POST",
      headers: { authorization: `Bearer ${bearer}`, "content-type": "application/json" },
      body: JSON.stringify({ message: {
        token: device.token,
        notification: { title: notification.title, body: notification.body },
        data: { notification_id: notification.id, target: notification.target ?? "", kind: notification.kind ?? "order" },
        android: { priority: "high", notification: { channel_id: "rafi_shop_orders" } },
      } }),
    });
    if (!response.ok) {
      const detail = await response.json().catch(() => ({}));
      if (detail?.error?.details?.some((item: { errorCode?: string }) => item.errorCode === "UNREGISTERED")) {
        await admin.from("device_tokens").update({ disabled_at: new Date().toISOString() }).eq("id", device.id);
      }
      return false;
    }
    return true;
  }));
  return results.every(Boolean);
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response("Method not allowed", { status: 405 });
  if (!webhookSecret || request.headers.get("x-rafi-push-secret") !== webhookSecret) return new Response("Unauthorized", { status: 401 });
  if (!serviceAccountRaw) return new Response("FCM is not configured", { status: 503 });
  const account = JSON.parse(serviceAccountRaw) as { project_id: string; client_email: string; private_key: string };
  const bearer = await accessToken(account);
  const { error: broadcastError } = await admin.rpc("process_due_broadcasts");
  if (broadcastError) return new Response("Could not process broadcasts", { status: 500 });
  const { data: jobs, error } = await admin.rpc("claim_push_jobs", { p_limit: 50 });
  if (error) return new Response("Could not claim notifications", { status: 500 });
  let sent = 0;
  for (const job of jobs ?? []) {
    let success = false;
    try { success = await sendNotification(job, account, bearer); }
    catch { success = false; }
    await admin.rpc("finish_push_job", { p_id: job.id, p_success: success });
    if (success) sent++;
  }
  return Response.json({ processed: jobs?.length ?? 0, sent });
});
