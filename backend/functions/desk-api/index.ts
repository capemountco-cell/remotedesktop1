// Desk API — the only server piece of Desk (iOS + Mac remote desktop).
// Runs as a Supabase Edge Function in the "fillsign" project.
//
// Actions (POST JSON {action, ...}):
//   ping                      -> health + which providers are configured
//   register  (Mac)           -> publish a Desk ID's reachable addresses (secret-protected)
//   resolve   (iPhone)        -> look up a Desk ID's addresses (pairing still needs the Mac's code)
//   assist    (iPhone)        -> Geek Squad: OpenAI diagnoses a Mac problem and proposes shell steps
//   speak     (iPhone)        -> ElevenLabs text-to-speech for the assistant's reply (base64 mp3)
//   release_upload (CI/admin) -> signed upload URL for the public desk-downloads bucket
//
// OpenAI and ElevenLabs keys live only in Supabase secrets; apps never see them.

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const OPENAI_MODEL = Deno.env.get("DESK_OPENAI_MODEL") ?? "gpt-4.1-mini";
const DAILY_AI_LIMIT = 150;

function openaiKey() {
  return Deno.env.get("OPENAI_API_KEY") ?? Deno.env.get("OPENAI_KEY") ?? "";
}
function elevenKey() {
  return (
    Deno.env.get("ELEVENLABS_API_KEY") ??
    Deno.env.get("ELEVEN_LABS_API_KEY") ??
    Deno.env.get("ELEVENLABS_KEY") ??
    Deno.env.get("XI_API_KEY") ??
    // Fall back to any secret whose name mentions ElevenLabs (the project's existing secret).
    Object.entries(Deno.env.toObject()).find(([k, v]) => /ELEVEN/i.test(k) && /KEY|TOKEN|SECRET/i.test(k) && v)?.[1] ??
    ""
  );
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  try {
    switch (body.action) {
      case "ping":
        return json({
          ok: true,
          openai: Boolean(openaiKey()),
          elevenlabs: Boolean(elevenKey()),
          voice_secret_names: Object.keys(Deno.env.toObject()).filter((k) => /ELEVEN|XI_/i.test(k)),
          model: OPENAI_MODEL,
        });
      case "register":
        return await register(body);
      case "resolve":
        return await resolve(body);
      case "assist":
        return await assist(body);
      case "speak":
        return await speak(body);
      case "release_upload":
        return await releaseUpload(body);
      default:
        return json({ error: "unknown_action" }, 400);
    }
  } catch (e) {
    return json({ error: "server_error", detail: String(e).slice(0, 200) }, 500);
  }
});

// ---------- Desk ID registry ----------

async function sha256(text: string) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function register(b: Record<string, unknown>) {
  const deskId = String(b.desk_id ?? "");
  const secret = String(b.secret ?? "");
  if (!/^[0-9]{9}$/.test(deskId) || secret.length < 32) return json({ error: "bad_request" }, 400);
  const addresses = (Array.isArray(b.addresses) ? b.addresses : [])
    .filter((a): a is string => typeof a === "string" && a.length <= 64)
    .slice(0, 12);
  const port = Number(b.port ?? 52400);
  if (!Number.isInteger(port) || port < 1 || port > 65535) return json({ error: "bad_port" }, 400);
  const hash = await sha256(secret);
  const existing = await rest(`desk_hosts?desk_id=eq.${deskId}&select=secret_hash`);
  if (Array.isArray(existing) && existing.length && existing[0].secret_hash !== hash) {
    return json({ error: "desk_id_taken" }, 409);
  }
  const row = {
    desk_id: deskId,
    name: String(b.name ?? "Mac").slice(0, 64),
    addresses,
    port,
    secret_hash: hash,
    app_version: String(b.app_version ?? "").slice(0, 32),
    updated_at: new Date().toISOString(),
  };
  await rest("desk_hosts?on_conflict=desk_id", "POST", row, "resolution=merge-duplicates");
  return json({ ok: true });
}

async function resolve(b: Record<string, unknown>) {
  const deskId = String(b.desk_id ?? "").replace(/\D/g, "");
  if (!/^[0-9]{9}$/.test(deskId)) return json({ error: "bad_desk_id" }, 400);
  const rows = await rest(`desk_hosts?desk_id=eq.${deskId}&select=desk_id,name,addresses,port,updated_at`);
  if (!Array.isArray(rows) || !rows.length) return json({ error: "not_found" }, 404);
  return json({ host: rows[0] });
}

// ---------- Geek Squad (OpenAI) ----------

const ASSIST_SCHEMA = {
  name: "desk_assist",
  strict: true,
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["reply", "spoken", "steps", "done"],
    properties: {
      reply: { type: "string", description: "What you found and what you will do next. Plain text, short paragraphs." },
      spoken: { type: "string", description: "One or two friendly sentences to read aloud." },
      steps: {
        type: "array",
        description: "Shell commands to run on the Mac next, in order. Empty when no command is needed.",
        items: {
          type: "object",
          additionalProperties: false,
          required: ["command", "purpose", "risk", "needs_admin"],
          properties: {
            command: { type: "string", description: "A single zsh command line for macOS. Non-interactive." },
            purpose: { type: "string", description: "Why this command, in a few words." },
            risk: { type: "string", enum: ["read_only", "low", "medium", "high"] },
            needs_admin: { type: "boolean", description: "True if it needs administrator rights (do not write sudo)." },
          },
        },
      },
      done: { type: "boolean", description: "True when the issue is resolved or nothing more can be done remotely." },
    },
  },
};

const ASSIST_SYSTEM = `You are Desk Geek Squad, a senior Mac IT technician working side by side with the user.
The user controls their Mac from an iPhone with the Desk remote desktop app. You can ask the app to run shell
commands on that Mac; the user approves each one, and the output comes back to you in the next message.

Rules:
- Diagnose before fixing: start with read-only commands (system_profiler, sw_vers, df -h, vm_stat, top -l 1 -n 10,
  pmset -g, networksetup, scutil, ifconfig, ping -c 3, log show --last 5m with a predicate, ls, defaults read, etc.).
- One to four commands per turn. Each command must finish on its own: no interactive prompts, no editors, no "top" without -l,
  no "ping" without -c, no tail -f. Keep output small (pipe to head -n 60 when output may be long).
- Never write "sudo". When a command needs administrator rights set needs_admin true; the Mac will ask its owner for the password.
- Mark risk honestly: read_only (changes nothing), low (easily undone: restart an app, flush DNS cache), medium (changes settings,
  deletes caches), high (deletes user data, changes system files, network or security settings). Avoid high-risk steps unless the
  user explicitly asked; never erase disks, never disable SIP or Gatekeeper, never exfiltrate data, never install software from
  unknown sources, never touch passwords or keychains.
- Prefer built-in macOS tools. Explain results in plain language. When a fix needs a GUI step, tell the user exactly where to click;
  they can see and control the Mac screen.
- If a screenshot of the Mac screen is attached, use it.
- Set done=true when the issue is solved or needs hands-on/hardware help, and say what to do next.`;

type ChatMessage = { role: "user" | "assistant"; content: string };

async function assist(b: Record<string, unknown>) {
  const key = openaiKey();
  if (!key) return json({ error: "openai_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  if (!(await bump(device))) return json({ error: "daily_limit_reached" }, 429);

  const history = (Array.isArray(b.messages) ? b.messages : [])
    .filter(
      (m): m is ChatMessage =>
        !!m && typeof m === "object" && ["user", "assistant"].includes((m as ChatMessage).role) &&
        typeof (m as ChatMessage).content === "string",
    )
    .slice(-30)
    .map((m) => ({ role: m.role, content: m.content.slice(0, 12000) }));
  if (!history.length) return json({ error: "no_messages" }, 400);

  const system = String(b.system_info ?? "").slice(0, 6000);
  const messages: unknown[] = [
    { role: "system", content: ASSIST_SYSTEM },
    { role: "system", content: `Current Mac snapshot (collected by Desk on the Mac):\n${system || "unavailable"}` },
    ...history,
  ];
  const shot = typeof b.screenshot_jpeg === "string" ? b.screenshot_jpeg : "";
  if (shot && shot.length < 1_500_000) {
    messages.push({
      role: "user",
      content: [
        { type: "text", text: "Current screenshot of the Mac screen:" },
        { type: "image_url", image_url: { url: `data:image/jpeg;base64,${shot}`, detail: "low" } },
      ],
    });
  }

  const r = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: OPENAI_MODEL,
      temperature: 0.2,
      max_tokens: 1200,
      response_format: { type: "json_schema", json_schema: ASSIST_SCHEMA },
      messages,
    }),
  });
  const text = await r.text();
  if (!r.ok) return json({ error: "openai_failed", status: r.status, detail: text.slice(0, 300) }, 502);
  const content = JSON.parse(text)?.choices?.[0]?.message?.content ?? "";
  const parsed = JSON.parse(content);
  parsed.steps = (parsed.steps ?? []).map((s: Record<string, unknown>) => guardStep(s));
  return json({ result: parsed, model: OPENAI_MODEL });
}

// Server-side safety net: anything matching these is forced to high risk and flagged blocked.
const BLOCKED = [
  /\brm\s+-[a-z]*r[a-z]*f?\s+(\/|~|\$HOME)\s*($|;|&)/i,
  /\bdiskutil\s+(erase|zero|secureerase|partitiondisk|apfs\s+delete)/i,
  /\bcsrutil\b/i,
  /\bspctl\s+--master-disable/i,
  /\bmkfs|\bdd\s+if=.*of=\/dev\//i,
  /security\s+(dump-keychain|find-generic-password|find-internet-password)/i,
  /:\(\)\s*\{\s*:\|:&\s*\};:/,
  /curl[^|]*\|\s*(ba|z)?sh/i,
];

export function guardStep(s: Record<string, unknown>) {
  const command = String(s.command ?? "").replace(/^\s*sudo\s+/, "");
  const blocked = BLOCKED.some((re) => re.test(command));
  return {
    command,
    purpose: String(s.purpose ?? ""),
    risk: blocked ? "high" : String(s.risk ?? "medium"),
    needs_admin: Boolean(s.needs_admin) || /^\s*sudo\s/.test(String(s.command ?? "")),
    blocked,
  };
}

// ---------- Voice (ElevenLabs) ----------

async function speak(b: Record<string, unknown>) {
  const key = elevenKey();
  if (!key) return json({ error: "elevenlabs_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  if (!(await bump(device))) return json({ error: "daily_limit_reached" }, 429);
  const text = String(b.text ?? "").trim().slice(0, 600);
  if (!text) return json({ error: "no_text" }, 400);
  const voice = /^[A-Za-z0-9]{10,40}$/.test(String(b.voice_id ?? ""))
    ? String(b.voice_id)
    : (Deno.env.get("DESK_ELEVENLABS_VOICE") ?? "JBFqnCBsd6RMkjVDRZzb");
  const r = await fetch(
    `https://api.elevenlabs.io/v1/text-to-speech/${voice}?output_format=mp3_44100_64`,
    {
      method: "POST",
      headers: { "xi-api-key": key, "Content-Type": "application/json", Accept: "audio/mpeg" },
      body: JSON.stringify({ text, model_id: "eleven_flash_v2_5" }),
    },
  );
  if (!r.ok) return json({ error: "elevenlabs_failed", status: r.status, detail: (await r.text()).slice(0, 200) }, 502);
  const buf = new Uint8Array(await r.arrayBuffer());
  let bin = "";
  for (let i = 0; i < buf.length; i += 0x8000) bin += String.fromCharCode(...buf.subarray(i, i + 0x8000));
  return json({ audio_mp3: btoa(bin) });
}

// ---------- Release uploads ----------

async function releaseUpload(b: Record<string, unknown>) {
  const token = String(b.token ?? "");
  const rows = await rest("desk_release_auth?id=eq.1&select=token_sha256");
  if (!token || !Array.isArray(rows) || !rows.length || rows[0].token_sha256 !== (await sha256(token))) {
    return json({ error: "unauthorized" }, 401);
  }
  const name = String(b.name ?? "");
  if (!/^[A-Za-z0-9._-]{1,80}$/.test(name)) return json({ error: "bad_name" }, 400);
  const r = await fetch(`${SUPABASE_URL}/storage/v1/object/upload/sign/desk-downloads/${name}`, {
    method: "POST",
    headers: { apikey: SERVICE, Authorization: `Bearer ${SERVICE}`, "x-upsert": "true", "Content-Type": "application/json" },
    body: "{}",
  });
  const data = await r.json();
  if (!r.ok) return json({ error: "sign_failed", detail: data }, 502);
  return json({
    upload_url: `${SUPABASE_URL}/storage/v1${data.url}`,
    public_url: `${SUPABASE_URL}/storage/v1/object/public/desk-downloads/${name}`,
  });
}

// ---------- helpers ----------

async function bump(device: string) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/desk_ai_bump`, {
    method: "POST",
    headers: { apikey: SERVICE, Authorization: `Bearer ${SERVICE}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_device: device, p_limit: DAILY_AI_LIMIT }),
  });
  if (!r.ok) return true; // never block support because the counter is down
  return (await r.json()) === true;
}

async function rest(path: string, method = "GET", body?: unknown, prefer?: string) {
  const headers: Record<string, string> = {
    apikey: SERVICE,
    Authorization: `Bearer ${SERVICE}`,
    "Content-Type": "application/json",
  };
  if (prefer) headers.Prefer = prefer;
  const r = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!r.ok) throw new Error(`rest ${method} ${path.split("?")[0]} ${r.status}: ${(await r.text()).slice(0, 120)}`);
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}
