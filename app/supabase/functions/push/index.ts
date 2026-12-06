// Sends one "you have a new message" alert through Firebase Cloud Messaging.
//
// The database calls this after a message is stored. The request carries only the recipient's
// push address and the sender's username, never the message (which the server cannot read anyway).
//
// Secrets (Supabase dashboard -> Edge Functions -> Secrets):
//   PUSH_SECRET          the same password stored in the app_config table (key 'push_secret')
//   FCM_SERVICE_ACCOUNT  the whole JSON of a Firebase service account key
//
// Deploy with "Verify JWT" switched OFF: the database authenticates with PUSH_SECRET instead.

const PUSH_SECRET = Deno.env.get("PUSH_SECRET") ?? "";
const SERVICE_ACCOUNT = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT") ?? "{}");

let cached: { token: string; expires: number } | null = null;

function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.expires - 60 > now) return cached.token;

  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({
    iss: SERVICE_ACCOUNT.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = String(SERVICE_ACCOUNT.private_key ?? "")
    .replace(/-----[A-Z ]+-----/g, "")
    .replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claim}`));
  const jwt = `${header}.${claim}.${b64url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  if (!res.ok) throw new Error(`token request failed: ${res.status}`);
  const json = await res.json();
  cached = { token: json.access_token, expires: now + (json.expires_in ?? 3600) };
  return cached.token;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });
  if (!PUSH_SECRET || req.headers.get("x-push-secret") !== PUSH_SECRET) {
    return new Response("unauthorized", { status: 401 });
  }

  let body: { token?: string; from?: string };
  try {
    body = await req.json();
  } catch {
    return new Response("bad request", { status: 400 });
  }
  const token = String(body.token ?? "");
  const from = String(body.from ?? "").replace(/[^a-z0-9_]/gi, "").slice(0, 20);
  if (token.length < 20 || !from) return new Response("bad request", { status: 400 });

  try {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${SERVICE_ACCOUNT.project_id}/messages:send`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${await accessToken()}` },
      body: JSON.stringify({
        message: {
          token,
          // data only: the app builds the notification itself, so it can respect the person's settings
          data: { from },
          android: { priority: "HIGH", ttl: "86400s" },
        },
      }),
    });
    return new Response(res.ok ? "sent" : `fcm ${res.status}`, { status: res.ok ? 200 : 502 });
  } catch (_e) {
    return new Response("failed", { status: 500 });
  }
});
