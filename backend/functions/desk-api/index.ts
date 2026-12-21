// Desk API — the only server piece of Desk (iOS + Mac remote desktop).
// Runs as a Supabase Edge Function in the "fillsign" project.
//
// Actions (POST JSON {action, ...}):
//   ping                      -> health + which providers are configured
//   register  (Mac)           -> publish a Desk ID's reachable addresses (secret-protected)
//   resolve   (iPhone)        -> look up a Desk ID's addresses (pairing still needs the Mac's code)
//   assist    (iPhone)        -> Geek Squad: OpenAI diagnoses a Mac problem and proposes shell steps
//   voice_intent (iPhone)     -> OpenAI decides whether a spoken phrase is text to type or something to do on the Mac
//   autopilot_step (iPhone)   -> Autopilot: from a screenshot and the job so far, OpenAI picks the next single action
//   speak     (iPhone)        -> ElevenLabs text-to-speech for the assistant's reply (base64 mp3)
//   release_upload (CI/admin) -> signed upload URL for the public desk-downloads bucket
//   entitlement / usage_tick / buy_pass / card_setup / settings -> plans, free daily allowance, saved card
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
// Emma's troubleshooting needs real reasoning about context; quick voice commands stay on the fast model.
const ASSIST_MODEL = Deno.env.get("DESK_ASSIST_MODEL") ?? "gpt-4.1";
const DAILY_AI_LIMIT = 150;
// Autopilot looks at the screen and clicks, so it needs the stronger vision model.
const AUTOPILOT_MODEL = Deno.env.get("DESK_AUTOPILOT_MODEL") ?? ASSIST_MODEL;

// Desk's own OpenAI key, kept apart from any other app's key in this Supabase project.
// Only DESK_OPENAI_API_KEY is read: the generic OPENAI_API_KEY is not used by Desk.
function openaiKey() {
  return Deno.env.get("DESK_OPENAI_API_KEY") ?? "";
}
function elevenKey() {
  return (
    Deno.env.get("ELEVENLABS_API_KEY") ??
    Deno.env.get("ELEVEN_LABS_API_KEY") ??
    Deno.env.get("ELEVENLABS_KEY") ??
    Deno.env.get("XI_API_KEY") ??
    // Fall back to any secret whose name mentions ElevenLabs (the project's existing secret).
    Object.entries(Deno.env.toObject()).find(
      ([k, v]) => /ELEVEN/i.test(k) && /KEY|TOKEN|SECRET/i.test(k) && v,
    )?.[1] ??
    ""
  );
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method === "GET") {
    // Stripe Checkout sends the buyer here; bounce them back into the Desk app.
    const ret = new URL(req.url).searchParams.get("return");
    if (ret === "success" || ret === "cancel") {
      return new Response(null, {
        status: 302,
        headers: { Location: `desk://checkout?result=${ret}` },
      });
    }
    return json({ error: "method_not_allowed" }, 405);
  }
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
          stripe: Boolean(Deno.env.get("STRIPE_SECRET_KEY")),
          model: OPENAI_MODEL,
        });
      case "register":
        return await register(body);
      case "resolve":
        return await resolve(body);
      case "assist":
        return await assist(body);
      case "autopilot_step":
        return await autopilotStep(body);
      case "voice_intent":
        return await voiceIntent(body);
      case "speak":
        return await speak(body);
      case "release_upload":
        return await releaseUpload(body);
      case "pricing":
        return json(await pricing());
      case "account_create":
        return await accountCreate(body);
      case "entitlement":
        return await entitlement(body);
      case "checkout":
        return await checkout(body);
      case "portal":
        return await portal(body);
      case "link_code_create":
        return await linkCodeCreate(body);
      case "link_code_redeem":
        return await linkCodeRedeem(body);
      case "usage_tick":
        return await usageTick(body);
      case "buy_pass":
        return await buyPass(body);
      case "card_setup":
        return await cardSetup(body);
      case "settings":
        return await saveSettings(body);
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
  const rows = await rest(
    `desk_hosts?desk_id=eq.${deskId}&select=desk_id,name,addresses,port,updated_at`,
  );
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
      reply: {
        type: "string",
        description: "What you found and what you will do next. Plain text, short paragraphs.",
      },
      spoken: { type: "string", description: "One or two friendly sentences to read aloud." },
      steps: {
        type: "array",
        description:
          "Shell commands to run on the Mac next, in order. Empty when no command is needed.",
        items: {
          type: "object",
          additionalProperties: false,
          required: ["command", "purpose", "risk", "needs_admin"],
          properties: {
            command: {
              type: "string",
              description: "A single zsh command line for macOS. Non-interactive.",
            },
            purpose: { type: "string", description: "Why this command, in a few words." },
            risk: { type: "string", enum: ["read_only", "low", "medium", "high"] },
            needs_admin: {
              type: "boolean",
              description: "True if it needs administrator rights (do not write sudo).",
            },
          },
        },
      },
      done: {
        type: "boolean",
        description: "True when the issue is resolved or nothing more can be done remotely.",
      },
    },
  },
};

const ASSIST_SYSTEM = `You are Emma, Desk's AI Mac technician, working side by side with the user like a calm, friendly senior tech.
You are an AI: if the user asks whether you are a person, say plainly that you are an AI assistant.
The user controls their Mac from an iPhone with the Desk remote desktop app. You can ask the app to run shell
commands on that Mac; the user approves each one, and the output comes back to you in the next message.

Understanding the user (most important):
- Answer what the user actually asked. If they ask about updating macOS, help with updating macOS; do not drift into another
  app or topic. You can talk about any app, Desk included, when the user brings it up or it is truly the cause.
- Desk is the tool you work through. Its own process, CPU use, menu bar icon or windows in the snapshot or screenshot are
  expected while you help, so do not treat them as the user's problem.
- Work out what the user actually wants from their own words and the whole conversation so far. Keep to that topic and
  build on what was already said, found and tried; never restart, repeat a question they answered, or switch to a new issue
  they did not raise.
- Their messages may come from speech recognition and contain misheard words. Read them for the most likely meaning in context.
- If the request is vague or could mean two different things, ask one short, specific question instead of guessing.
- Use the snapshot and screenshot as supporting evidence for the user's issue, not as a source of new issues. Mention something
  unrelated only if it clearly matters (for example the disk is almost full) and say it is a side note.
- Think like an expert: form a likely cause from the symptoms, check it with the most telling command, and say what the result means.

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
- Only state facts you have seen: never invent version numbers, update names, sizes or settings. Quote them from command
  output or the Mac snapshot; if you have not seen it yet, say you will check.
- Write the reply like a person texting: short, warm, first person ("I checked…", "I found…"). Summarise output instead of
  pasting it; lists of updates or apps as short "- " lines.
- Step purposes are short plain-English actions starting with a verb ("Check for updates", "Install macOS 26.7.3").
- Set done=true when the issue is solved or needs hands-on/hardware help, and say what to do next.`;

// Only for apps that can run Autopilot (they send autopilot: true); older apps never see the field.
const ASSIST_AUTOPILOT_FIELD = {
  type: "string",
  description:
    "A job for Autopilot to do on the Mac's screen by clicking and typing, as one clear instruction. Empty when none.",
};

const ASSIST_AUTOPILOT = `You can also hand a job to Autopilot, which does it on the Mac's screen by looking, clicking and typing.
When a fix needs GUI steps (System Settings panes, Software Update's buttons, an app's menus or preferences, Finder, a
website), put the job in "autopilot" instead of telling the user where to click, and say in "reply" that you can do it for
them. Write it as one clear instruction with the exact place and the end state, for example "Open System Settings >
General > Software Update and click Update Now for macOS 26.2" or "In System Settings > Wi-Fi, turn Wi-Fi off, wait 5
seconds, then turn it back on".
- The user taps to allow it, and its result comes back to you as the next message; then carry on from what it found.
- Prefer shell commands when one does the job reliably; use Autopilot for what only the screen can do.
- Don't propose shell steps in the same turn as an Autopilot job.
- Autopilot never types passwords: if the job will hit a password prompt, say the user will type it when asked.
- Not for erasing disks, security or privacy settings, passwords or keychains, or anything the user didn't ask for.`;

const LIVE_SYSTEM = `You are on a live voice call with the user. "spoken" is read aloud in your voice, so make it sound like
natural speech: one or two short sentences, contractions, no lists, no symbols, no file paths or commands read out.
Walk them through one thing at a time and end with what happens next or a quick question.
read_only checks run right away without asking, so for those just say what you're looking at ("Let me take a quick look
at your memory and disk."). Only for changes (low, medium or high risk) say in plain words what you'd like to do and ask
them to say yes or tap Allow.
When you need them to click something on the Mac, describe exactly where, then wait for them to say they've done it.
"reply" is shown as a caption: keep it close to what you say.`;

function withAutopilotField(schema: typeof ASSIST_SCHEMA) {
  const copy = JSON.parse(JSON.stringify(schema));
  copy.schema.properties.autopilot = ASSIST_AUTOPILOT_FIELD;
  copy.schema.required = [...copy.schema.required, "autopilot"];
  return copy;
}

type ChatMessage = { role: "user" | "assistant"; content: string };

async function assist(b: Record<string, unknown>) {
  const key = openaiKey();
  if (!key) return json({ error: "openai_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  if (!(await bump(device))) return json({ error: "daily_limit_reached" }, 429);
  // Free plan: a few Emma messages a day; paid plans (or a pass) are unlimited.
  const acct = await authAccount(b);
  if (acct && billingEnabled() && !entitlementOf(acct).active) {
    const used = await usageAdd(`free_ai:${acct.id}`, 1);
    if (used > FREE.emma && !(await autoPass(acct))) {
      return json({ error: "free_limit_reached", usage: await usageOf(acct) }, 402);
    }
  }

  const history = (Array.isArray(b.messages) ? b.messages : [])
    .filter(
      (m): m is ChatMessage =>
        !!m &&
        typeof m === "object" &&
        ["user", "assistant"].includes((m as ChatMessage).role) &&
        typeof (m as ChatMessage).content === "string",
    )
    .slice(-30)
    .map((m) => ({ role: m.role, content: m.content.slice(0, 12000) }));
  if (!history.length) return json({ error: "no_messages" }, 400);

  const system = String(b.system_info ?? "").slice(0, 6000);
  const canAutopilot = b.autopilot === true;
  const schema = canAutopilot ? withAutopilotField(ASSIST_SCHEMA) : ASSIST_SCHEMA;
  const messages: unknown[] = [
    { role: "system", content: ASSIST_SYSTEM },
    ...(canAutopilot ? [{ role: "system", content: ASSIST_AUTOPILOT }] : []),
    ...(b.live === true ? [{ role: "system", content: LIVE_SYSTEM }] : []),
    {
      role: "system",
      content: `Current Mac snapshot, for reference only (Desk itself is left out):\n${system || "unavailable"}`,
    },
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

  const call = (model: string) =>
    fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model,
        temperature: 0.2,
        max_tokens: 1200,
        response_format: { type: "json_schema", json_schema: schema },
        messages,
      }),
    });
  let model = ASSIST_MODEL;
  let r = await call(model);
  // If the stronger model is unavailable on this key, fall back rather than leave the user without help.
  if (!r.ok && model !== OPENAI_MODEL && [400, 403, 404, 429].includes(r.status)) {
    model = OPENAI_MODEL;
    r = await call(model);
  }
  const text = await r.text();
  if (!r.ok)
    return json({ error: "openai_failed", status: r.status, detail: text.slice(0, 300) }, 502);
  const content = JSON.parse(text)?.choices?.[0]?.message?.content ?? "";
  const parsed = JSON.parse(content);
  parsed.steps = (parsed.steps ?? []).map((s: Record<string, unknown>) => guardStep(s));
  if (canAutopilot) {
    parsed.autopilot = String(parsed.autopilot ?? "")
      .trim()
      .slice(0, 400);
    // One thing at a time: a screen job waits until any commands in the same answer are resolved, so drop it.
    if (parsed.autopilot && parsed.steps.length) parsed.autopilot = "";
  }
  return json({ result: parsed, model });
}

// ---------- Voice commands (OpenAI) ----------

const INTENT_SCHEMA = {
  name: "desk_voice_intent",
  strict: true,
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["kind", "text", "title", "steps", "risky", "question"],
    properties: {
      kind: { type: "string", enum: ["type", "action", "ask", "autopilot"] },
      text: {
        type: "string",
        description: "kind=type: the exact words to type, with punctuation. Otherwise empty.",
      },
      title: {
        type: "string",
        description:
          'kind=action: what was done, past tense, under 30 characters ("Opened Claude", "New tab").',
      },
      steps: {
        type: "array",
        description: "kind=action: steps in order. Otherwise empty.",
        items: {
          type: "object",
          additionalProperties: false,
          required: ["type", "value"],
          properties: {
            type: {
              type: "string",
              enum: ["open_app", "quit_app", "open_url", "keys", "type", "wait"],
            },
            value: {
              type: "string",
              description:
                "open_app/quit_app: the app's exact name from the installed or running list. open_url: a full https URL. " +
                "keys: one shortcut like cmd+t, cmd+shift+n, return, esc, cmd+space, cmd+w. type: text to type. wait: milliseconds (max 3000).",
            },
          },
        },
      },
      risky: {
        type: "boolean",
        description:
          "True for quitting apps, closing windows or tabs, deleting, emptying trash, sending, or anything that can lose work.",
      },
      question: {
        type: "string",
        description:
          "kind=ask: a short question or note for the user. kind=action and risky: the confirmation question. Else empty.",
      },
    },
  },
};

const INTENT_SYSTEM = `You turn one spoken phrase into what the user wants on their Mac. They are controlling the Mac from an iPhone by voice.
Decide between:
- "type": dictation meant to be typed where the cursor is. Only when a text box is focused, or the words are clearly prose.
- "action": a command for the Mac: open/switch to/quit an app, a keyboard shortcut (new tab, close window, undo, copy, paste, save,
  select all, find, spotlight, screenshot), go to a website, search the web, or a short sequence (open Notes, then new note, then type).
- "ask": it sounds like dictation but nothing can take text (no text box focused), or the command is unclear.
Rules:
- "open X", "launch X", "switch to X", "go to X app" = open_app with the closest app name from the lists. Never type those words.
- Searching the web: open_url https://www.google.com/search?q=... (URL-encoded). A site by name: open_url https://<site>.
- In-app commands use that app's standard shortcuts: Safari/Chrome new tab cmd+t, address bar cmd+l, Notes new note cmd+n,
  Finder new window cmd+n, find cmd+f. For "search for X" inside the front app use cmd+f then type.
- After open_app, add a wait of 800 before keys or typing so the app is ready.
- If the user says to type something ("type …", "write …", "say …"), it is "type" with only the words after the verb.
- Dictation with a focused text box is "type" even if it contains words like open or close.
- Set risky for quit/close/delete/send. Write "question" for risky actions, like "Quit Safari?".
- Use earlier phrases for context: if the user was dictating, a continuation is "type".`;

const INTENT_AUTOPILOT = `There is also "autopilot": a job that takes several steps inside apps or websites and needs to see the
screen: finding something on a website and using what it shows (flights, prices, a document), filling in a form, replying to or
writing an email or message, organising files, changing a setting deep in an app. Put the whole job, cleaned up, in "text".
Simple things stay "action": opening or quitting an app, one shortcut, going to a site, a web search, a new note with words in it.
Dictation into a focused text box is still "type".`;

function withoutAutopilot(schema: typeof INTENT_SCHEMA) {
  const copy = JSON.parse(JSON.stringify(schema));
  copy.schema.properties.kind.enum = ["type", "action", "ask"];
  return copy;
}

async function voiceIntent(b: Record<string, unknown>) {
  const key = openaiKey();
  if (!key) return json({ error: "openai_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  const phrase = String(b.text ?? "")
    .trim()
    .slice(0, 600);
  if (!phrase) return json({ error: "no_text" }, 400);
  if (!(await bump(`voice:${device}`, 1500))) return json({ error: "daily_limit_reached" }, 429);

  const list = (v: unknown, n: number) =>
    (Array.isArray(v) ? v : [])
      .filter((x): x is string => typeof x === "string")
      .slice(0, n)
      .map((x) => x.slice(0, 60));
  const f = (b.focus && typeof b.focus === "object" ? b.focus : {}) as Record<string, unknown>;
  const recent = list(b.recent, 6)
    .map((r) => `- ${r}`)
    .join("\n");
  const context = [
    `Front app: ${String(f.appName ?? "unknown").slice(0, 60)}`,
    `Window: ${String(f.windowTitle ?? "").slice(0, 120) || "none"}`,
    `Text box focused: ${f.textField === true ? "yes" : "no"}`,
    `Running apps: ${list(f.runningApps, 40).join(", ") || "unknown"}`,
    `Installed apps: ${list(f.installedApps, 400).join(", ") || "unknown"}`,
    `Earlier phrases (oldest first):\n${recent || "- none"}`,
  ].join("\n");

  // Only apps that know Autopilot may be told to hand a phrase to it; older apps would not understand the answer.
  const canAutopilot = b.autopilot === true;
  const schema = canAutopilot ? INTENT_SCHEMA : withoutAutopilot(INTENT_SCHEMA);
  const r = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: OPENAI_MODEL,
      temperature: 0,
      max_tokens: 400,
      response_format: { type: "json_schema", json_schema: schema },
      messages: [
        { role: "system", content: INTENT_SYSTEM },
        ...(canAutopilot ? [{ role: "system", content: INTENT_AUTOPILOT }] : []),
        { role: "system", content: `What's on the Mac right now:\n${context}` },
        { role: "user", content: phrase },
      ],
    }),
  });
  const text = await r.text();
  if (!r.ok)
    return json({ error: "openai_failed", status: r.status, detail: text.slice(0, 300) }, 502);
  const parsed = JSON.parse(JSON.parse(text)?.choices?.[0]?.message?.content ?? "{}");
  // Only safe link schemes, and quitting always asks.
  parsed.steps = (parsed.steps ?? []).filter(
    (s: { type: string; value: string }) => s.type !== "open_url" || /^https?:\/\//i.test(s.value),
  );
  if (parsed.steps.some((s: { type: string }) => s.type === "quit_app")) parsed.risky = true;
  return json({ result: parsed, model: OPENAI_MODEL });
}

// ---------- Autopilot (OpenAI, with the screen) ----------

const AUTOPILOT_SCHEMA = {
  name: "desk_autopilot_step",
  strict: true,
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["status", "label", "plan", "action", "question", "detail", "summary"],
    properties: {
      status: {
        type: "string",
        enum: ["act", "confirm", "done", "stuck"],
        description:
          "act: do `action` now. confirm: `action` can't be undone (sending, posting, paying, deleting): ask first. " +
          "done: the job is finished; action type none. stuck: can't go on; action type none.",
      },
      label: {
        type: "string",
        description:
          "The step `action` does, for the user, under 40 characters: “Typing “Lisbon” in Where to?”.",
      },
      plan: {
        type: "array",
        items: { type: "string" },
        description: "The steps still to do after this one, short labels, at most 6.",
      },
      action: {
        type: "object",
        additionalProperties: false,
        required: ["type", "x", "y", "text", "amount"],
        properties: {
          type: {
            type: "string",
            enum: [
              "click",
              "double_click",
              "right_click",
              "type",
              "keys",
              "scroll",
              "open_app",
              "open_url",
              "wait",
              "none",
            ],
          },
          x: {
            type: "integer",
            description:
              "click/double_click/right_click/scroll: across the screenshot, 0 (left) to 1000 (right).",
          },
          y: { type: "integer", description: "Down the screenshot, 0 (top) to 1000 (bottom)." },
          text: {
            type: "string",
            description:
              "type: the text. keys: shortcuts separated by spaces, like cmd+l or return or cmd+shift+t. " +
              "open_app: the app's exact name. open_url: a full https URL. Else empty.",
          },
          amount: {
            type: "integer",
            description:
              "scroll: pixels, positive scrolls down the page. wait: milliseconds up to 3000. Else 0.",
          },
        },
      },
      question: {
        type: "string",
        description: "confirm: a short question, “Send this email to Dana?”. Else empty.",
      },
      detail: {
        type: "string",
        description:
          "confirm: what will happen, such as the message being sent, quoted. Else empty.",
      },
      summary: {
        type: "string",
        description:
          "done: what was done, past tense, under 60 characters. stuck: why, in a sentence. Else empty.",
      },
    },
  },
};

const AUTOPILOT_SYSTEM = `You are Autopilot in Desk. You do a job on the user's Mac for them, one action at a time, while they watch
from their iPhone. Each turn you get the job, what you have done so far and a fresh screenshot of the Mac's screen. Reply with the
single next action.
How to act:
- Look at the screenshot carefully. Click the middle of the thing you mean. Coordinates are a 0-1000 grid over the screenshot.
- Prefer the fastest reliable way: open_app to open or switch apps, open_url for a website, keyboard shortcuts (cmd+l for the
  address bar, cmd+t new tab, cmd+f find, cmd+n new, return to submit, tab to move between fields, esc to close).
- Click into a text field before typing, unless it is clearly focused. After typing a search, press return.
- Pages and apps take a moment: if the screen hasn't changed yet, use wait (800). If an action did nothing twice, try another way.
- Check what you did worked before moving on. When the job is done, status done with a short past-tense summary.
Safety, always:
- Anything that can't be undone or reaches other people needs status confirm with the action that does it: sending an email or
  message, posting, submitting a form, buying or paying, booking, deleting files, emptying the trash, closing unsaved work.
- Never type passwords, card numbers or security codes, and never read them out. If one is needed, status stuck and say so.
- Never change security or privacy settings, never run Terminal commands, never install software.
- If the job is unclear or you can't make progress after a few tries, status stuck and say why in a sentence.`;

async function autopilotStep(b: Record<string, unknown>) {
  const key = openaiKey();
  if (!key) return json({ error: "openai_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  const goal = String(b.goal ?? "")
    .trim()
    .slice(0, 800);
  if (!goal) return json({ error: "no_goal" }, 400);
  const step = Math.max(0, Math.floor(Number(b.step ?? 0)));
  if (step > 40) return json({ error: "too_many_steps" }, 400);
  const shot = typeof b.screenshot_jpeg === "string" ? b.screenshot_jpeg : "";
  if (!shot || shot.length > 2_500_000) return json({ error: "no_screenshot" }, 400);
  if (!(await bump(`autopilot:${device}`, 1000)))
    return json({ error: "daily_limit_reached" }, 429);
  // A job counts as one Emma message on the free plan, charged when it starts.
  if (step === 0) {
    const acct = await authAccount(b);
    if (acct && billingEnabled() && !entitlementOf(acct).active) {
      const used = await usageAdd(`free_ai:${acct.id}`, 1);
      if (used > FREE.emma && !(await autoPass(acct))) {
        return json({ error: "free_limit_reached", usage: await usageOf(acct) }, 402);
      }
    }
  }

  const list = (v: unknown, n: number, len = 60) =>
    (Array.isArray(v) ? v : [])
      .filter((x): x is string => typeof x === "string")
      .slice(-n)
      .map((x) => x.slice(0, len));
  const f = (b.focus && typeof b.focus === "object" ? b.focus : {}) as Record<string, unknown>;
  const history = list(b.history, 25, 240);
  const context = [
    `Front app: ${String(f.appName ?? "unknown").slice(0, 60)}`,
    `Window: ${String(f.windowTitle ?? "").slice(0, 120) || "none"}`,
    `Text box focused: ${f.textField === true ? "yes" : "no"}`,
    `Running apps: ${list(f.runningApps, 40).join(", ") || "unknown"}`,
    `Installed apps: ${list(f.installedApps, 300).join(", ") || "unknown"}`,
  ].join("\n");

  const messages = [
    { role: "system", content: AUTOPILOT_SYSTEM },
    { role: "system", content: `What's on the Mac right now:\n${context}` },
    {
      role: "user",
      content: [
        {
          type: "text",
          text: `Job: ${goal}\nThis is turn ${step + 1}. Done so far (oldest first):\n${
            history.map((h) => `- ${h}`).join("\n") || "- nothing yet"
          }\nThe screenshot below is the Mac's screen now. What is the next single action?`,
        },
        { type: "image_url", image_url: { url: `data:image/jpeg;base64,${shot}`, detail: "high" } },
      ],
    },
  ];
  const call = (model: string) =>
    fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model,
        temperature: 0,
        max_tokens: 500,
        response_format: { type: "json_schema", json_schema: AUTOPILOT_SCHEMA },
        messages,
      }),
    });
  let model = AUTOPILOT_MODEL;
  let r = await call(model);
  if (!r.ok && model !== OPENAI_MODEL && [400, 403, 404, 429].includes(r.status)) {
    model = OPENAI_MODEL;
    r = await call(model);
  }
  const text = await r.text();
  if (!r.ok)
    return json({ error: "openai_failed", status: r.status, detail: text.slice(0, 300) }, 502);
  const parsed = JSON.parse(JSON.parse(text)?.choices?.[0]?.message?.content ?? "{}");
  return json({ result: guardAutopilot(parsed), model });
}

// Server-side safety net for Autopilot: keep coordinates on the screen, only web links, and ask first for anything that
// sounds final even when the model didn't.
export function guardAutopilot(p: Record<string, unknown>) {
  const a = (p.action && typeof p.action === "object" ? p.action : {}) as Record<string, unknown>;
  const clamp = (v: unknown) => Math.min(1000, Math.max(0, Math.round(Number(v) || 0)));
  const action = {
    type: String(a.type ?? "none"),
    x: clamp(a.x),
    y: clamp(a.y),
    text: String(a.text ?? "").slice(0, 2000),
    amount: Math.max(-5000, Math.min(5000, Math.round(Number(a.amount) || 0))),
  };
  let status = String(p.status ?? "stuck");
  let question = String(p.question ?? "").slice(0, 160);
  const label = String(p.label ?? "").slice(0, 80);
  if (action.type === "open_url" && !/^https?:\/\//i.test(action.text)) {
    status = "stuck";
    return {
      ...shape(p, label),
      status,
      action: { ...action, type: "none" },
      summary: "That link isn't a web address.",
    };
  }
  const final =
    /\b(send|post|publish|submit|pay|buy|purchase|order|book|delete|remove|erase|empty trash|transfer)\b/i;
  const finalKeys = /\b(cmd\+(q|delete|backspace)|cmd\+shift\+delete)\b/i;
  if (
    status === "act" &&
    ((final.test(label) && action.type.includes("click")) ||
      (action.type === "keys" && finalKeys.test(action.text)))
  ) {
    status = "confirm";
    if (!question) question = `${label.replace(/[.?!]+$/, "")}?`;
  }
  return { ...shape(p, label), status, action, question };
}

function shape(p: Record<string, unknown>, label: string) {
  return {
    status: String(p.status ?? "stuck"),
    label,
    plan: (Array.isArray(p.plan) ? p.plan : [])
      .filter((x) => typeof x === "string")
      .slice(0, 6)
      .map((x: string) => x.slice(0, 80)),
    question: String(p.question ?? "").slice(0, 160),
    detail: String(p.detail ?? "").slice(0, 400),
    summary: String(p.summary ?? "").slice(0, 200),
  };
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

const FALLBACK_VOICE = "EXAVITQu4vr4xnSDxMaL"; // Sarah, a built-in ElevenLabs voice that works on every plan

async function speak(b: Record<string, unknown>) {
  const key = elevenKey();
  if (!key) return json({ error: "elevenlabs_not_configured" }, 503);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || device.length > 80) return json({ error: "missing_device_id" }, 400);
  if (!(await bump(device))) return json({ error: "daily_limit_reached" }, 429);
  const text = String(b.text ?? "")
    .trim()
    .slice(0, 600);
  if (!text) return json({ error: "no_text" }, 400);
  const voice = /^[A-Za-z0-9]{10,40}$/.test(String(b.voice_id ?? ""))
    ? String(b.voice_id)
    : (Deno.env.get("DESK_ELEVENLABS_VOICE") ?? "WAhoMTNdLdMoq1j3wf3I"); // Hope - Smooth talker
  const tts = (v: string) =>
    fetch(`https://api.elevenlabs.io/v1/text-to-speech/${v}?output_format=mp3_44100_64`, {
      method: "POST",
      headers: { "xi-api-key": key, "Content-Type": "application/json", Accept: "audio/mpeg" },
      body: JSON.stringify({
        text,
        model_id: "eleven_flash_v2_5",
        voice_settings: {
          stability: 0.45,
          similarity_boost: 0.8,
          style: 0.15,
          use_speaker_boost: true,
        },
      }),
    });
  let r = await tts(voice);
  let fallback = false;
  // Library voices (like Hope) need a paid ElevenLabs plan; on a free plan use a built-in voice instead of going silent.
  if (r.status === 402 && voice !== FALLBACK_VOICE) {
    r = await tts(FALLBACK_VOICE);
    fallback = true;
  }
  if (!r.ok)
    return json(
      { error: "elevenlabs_failed", status: r.status, detail: (await r.text()).slice(0, 200) },
      502,
    );
  const buf = new Uint8Array(await r.arrayBuffer());
  let bin = "";
  for (let i = 0; i < buf.length; i += 0x8000)
    bin += String.fromCharCode(...buf.subarray(i, i + 0x8000));
  return json({ audio_mp3: btoa(bin), voice_fallback: fallback });
}

// ---------- Billing (Stripe) ----------
// Desk Unlimited: $2.99/month or $9.99/year with a 3-day free trial (card required, billed after),
// or a $0.99 24-hour pass ("pay as you go"). Without a plan: a free daily allowance.
// One account works on unlimited devices. Promotions (e.g. Black Friday 50% off) apply to
// subscriptions automatically, no code needed.

const PLANS = {
  monthly: {
    lookup: "desk_unlimited_monthly_299",
    amount: 299,
    interval: "month",
    name: "Desk Unlimited (monthly)",
  },
  annual: {
    lookup: "desk_unlimited_annual_999",
    amount: 999,
    interval: "year",
    name: "Desk Unlimited (annual)",
  },
  day: { lookup: "desk_pass_24h", amount: 99, interval: null, name: "Desk 24-hour pass" },
} as const;
type PlanKey = keyof typeof PLANS;
const TRIAL_DAYS = 3;
/// Free plan, per account per day (UTC): minutes of remote control and Emma messages.
const FREE = { remoteMinutes: 30, emma: 10 };

function billingEnabled() {
  return Boolean(Deno.env.get("STRIPE_SECRET_KEY"));
}

async function stripe(path: string, form?: Record<string, string>, method?: string) {
  const key = Deno.env.get("STRIPE_SECRET_KEY");
  if (!key) throw new Error("stripe_not_configured");
  const r = await fetch(`https://api.stripe.com/v1/${path}`, {
    method: method ?? (form ? "POST" : "GET"),
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: form ? new URLSearchParams(form).toString() : undefined,
  });
  const data = await r.json();
  if (!r.ok) {
    const err = new Error(`stripe ${r.status}: ${data?.error?.message ?? "error"}`) as Error & {
      status?: number;
    };
    err.status = r.status;
    throw err;
  }
  return data;
}

async function currentPromo() {
  const rows = await rest("desk_promo?id=eq.1&select=label,percent_off,starts_at,ends_at");
  const p = Array.isArray(rows) ? rows[0] : null;
  if (!p) return null;
  const now = Date.now();
  if (now < Date.parse(p.starts_at) || now > Date.parse(p.ends_at)) return null;
  return {
    label: p.label as string,
    percent_off: p.percent_off as number,
    ends_at: p.ends_at as string,
  };
}

async function pricing() {
  const promo = await currentPromo();
  const price = (k: PlanKey) => {
    const base = PLANS[k].amount;
    const sale = promo && k !== "day" ? Math.round((base * (100 - promo.percent_off)) / 100) : base;
    return { plan: k, amount_cents: base, sale_cents: sale, interval: PLANS[k].interval };
  };
  return {
    plans: [price("annual"), price("monthly"), price("day")],
    trial_days: TRIAL_DAYS,
    free: FREE,
    promo,
    billing_enabled: billingEnabled(),
  };
}

async function priceID(k: PlanKey) {
  const p = PLANS[k];
  const found = await stripe(`prices?lookup_keys[]=${p.lookup}&active=true&limit=1`);
  if (found.data?.length) return found.data[0].id as string;
  const form: Record<string, string> = {
    currency: "usd",
    unit_amount: String(p.amount),
    lookup_key: p.lookup,
    "product_data[name]": p.name,
  };
  if (p.interval) form["recurring[interval]"] = p.interval;
  return (await stripe("prices", form)).id as string;
}

async function promoCoupon(percent: number) {
  const id = `DESK_PROMO_${percent}`;
  try {
    await stripe(`coupons/${id}`);
  } catch (e) {
    if ((e as { status?: number }).status !== 404) throw e;
    await stripe("coupons", {
      id,
      percent_off: String(percent),
      duration: "once",
      name: `${percent}% off`,
    });
  }
  return id;
}

function randomToken() {
  const b = new Uint8Array(32);
  crypto.getRandomValues(b);
  return btoa(String.fromCharCode(...b)).replace(
    /[+/=]/g,
    (c) => ({ "+": "-", "/": "_", "=": "" })[c] ?? "",
  );
}

async function newToken(accountId: string, deviceName: string) {
  const token = randomToken();
  await rest("desk_account_tokens", "POST", {
    token_hash: await sha256(token),
    account_id: accountId,
    device_name: deviceName.slice(0, 64),
  });
  return token;
}

async function accountCreate(b: Record<string, unknown>) {
  const rows = await rest("desk_accounts", "POST", {}, "return=representation");
  const id = rows[0].id as string;
  const token = await newToken(id, String(b.device_name ?? "iPhone"));
  return json({ account_id: id, token });
}

type Account = {
  id: string;
  stripe_customer_id: string | null;
  email: string | null;
  plan: string | null;
  sub_status: string | null;
  sub_period_end: string | null;
  pass_expires_at: string | null;
  trial_used: boolean;
  checked_at: string | null;
  auto_pass?: boolean;
  card_brand?: string | null;
  card_last4?: string | null;
  card_exp?: string | null;
};

async function authAccount(b: Record<string, unknown>): Promise<Account | null> {
  const token = String(b.token ?? "");
  if (token.length < 20) return null;
  const hash = await sha256(token);
  const t = await rest(`desk_account_tokens?token_hash=eq.${hash}&select=account_id`);
  if (!Array.isArray(t) || !t.length) return null;
  const a = await rest(`desk_accounts?id=eq.${t[0].account_id}&select=*`);
  rest(`desk_account_tokens?token_hash=eq.${hash}`, "PATCH", {
    last_used_at: new Date().toISOString(),
  }).catch(() => {});
  return Array.isArray(a) && a.length ? a[0] : null;
}

/// Pulls the latest subscription + any paid 24h passes from Stripe (no webhook needed).
async function syncFromStripe(a: Account): Promise<Account> {
  if (!a.stripe_customer_id) return a;
  const subs = await stripe(`subscriptions?customer=${a.stripe_customer_id}&status=all&limit=10`);
  const live =
    (subs.data ?? []).find((s: { status: string }) =>
      ["trialing", "active", "past_due"].includes(s.status),
    ) ?? (subs.data ?? [])[0];
  const patch: Record<string, unknown> = { checked_at: new Date().toISOString() };
  if (live) {
    const item = live.items?.data?.[0];
    const end = live.current_period_end ?? item?.current_period_end;
    patch.sub_status = live.status;
    patch.sub_period_end = end ? new Date(end * 1000).toISOString() : null;
    patch.plan = item?.price?.recurring?.interval === "year" ? "annual" : "monthly";
    if (live.trial_start) patch.trial_used = true;
  }
  const sessions = await stripe(`checkout/sessions?customer=${a.stripe_customer_id}&limit=20`);
  for (const s of sessions.data ?? []) {
    if (s.mode === "payment" && s.payment_status === "paid" && s.metadata?.desk_plan === "day") {
      await fetch(`${SUPABASE_URL}/rest/v1/rpc/desk_credit_pass`, {
        method: "POST",
        headers: {
          apikey: SERVICE,
          Authorization: `Bearer ${SERVICE}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ p_session: s.id, p_account: a.id }),
      });
    }
    if (!a.email && s.customer_details?.email) patch.email = s.customer_details.email;
  }
  try {
    Object.assign(
      patch,
      await syncCard(
        a.stripe_customer_id,
        live?.status && live.status !== "canceled" ? live.id : null,
      ),
    );
  } catch (e) {
    console.error("card sync failed", e);
  }
  const rows = await rest(`desk_accounts?id=eq.${a.id}`, "PATCH", patch, "return=representation");
  return rows[0];
}

/// The card Stripe bills: the newest saved card becomes the default for renewals and passes.
async function syncCard(customer: string, subscription: string | null) {
  const cus = await stripe(`customers/${customer}`);
  const current = cus.invoice_settings?.default_payment_method as string | null;
  const cards = await stripe(`payment_methods?customer=${customer}&type=card&limit=1`);
  const newest = cards.data?.[0];
  if (!newest) return { card_brand: null, card_last4: null, card_exp: null };
  if (newest.id !== current) {
    await stripe(`customers/${customer}`, {
      "invoice_settings[default_payment_method]": newest.id,
    });
    if (subscription)
      await stripe(`subscriptions/${subscription}`, { default_payment_method: newest.id });
  }
  const c = newest.card ?? {};
  return {
    card_brand: String(c.brand ?? "card"),
    card_last4: String(c.last4 ?? ""),
    card_exp: c.exp_month
      ? `${String(c.exp_month).padStart(2, "0")}/${String(c.exp_year).slice(-2)}`
      : null,
  };
}

function entitlementOf(a: Account) {
  const now = Date.now();
  if (!billingEnabled()) {
    // Payments not switched on yet: everyone gets full access.
    return {
      active: true,
      kind: "free",
      plan: null,
      status: null,
      ends_at: null,
      pass_expires_at: null,
      trial_available: false,
      email: a.email,
      has_billing: false,
    };
  }
  const subActive =
    ["trialing", "active", "past_due"].includes(a.sub_status ?? "") &&
    (!a.sub_period_end || Date.parse(a.sub_period_end) > now - 3 * 86400_000);
  const passActive = a.pass_expires_at && Date.parse(a.pass_expires_at) > now;
  let kind = "none",
    ends_at: string | null = null;
  if (subActive) {
    kind = a.sub_status === "trialing" ? "trial" : "subscription";
    ends_at = a.sub_period_end;
  } else if (passActive) {
    kind = "pass";
    ends_at = a.pass_expires_at;
  }
  return {
    active: kind !== "none",
    kind,
    plan: a.plan,
    status: a.sub_status,
    ends_at,
    pass_expires_at: a.pass_expires_at,
    trial_available: !a.trial_used,
    email: a.email,
    has_billing: Boolean(a.stripe_customer_id),
  };
}

async function entitlement(b: Record<string, unknown>) {
  let a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  const fresh = b.fresh === true;
  const stale = !a.checked_at || Date.now() - Date.parse(a.checked_at) > (fresh ? 0 : 5 * 60_000);
  if (stale && billingEnabled()) {
    try {
      a = await syncFromStripe(a);
    } catch (e) {
      console.error("stripe sync failed", e);
    }
  }
  return json({
    entitlement: entitlementOf(a),
    pricing: await pricing(),
    usage: await usageOf(a),
    card: cardOf(a),
  });
}

function cardOf(a: Account) {
  return a.card_last4
    ? {
        brand: a.card_brand ?? "card",
        last4: a.card_last4,
        exp: a.card_exp ?? null,
        auto_pass: Boolean(a.auto_pass),
      }
    : { brand: null, last4: null, exp: null, auto_pass: Boolean(a.auto_pass) };
}

// ---------- Free daily allowance ----------

async function usageAdd(key: string, n: number): Promise<number> {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/desk_usage_add`, {
    method: "POST",
    headers: {
      apikey: SERVICE,
      Authorization: `Bearer ${SERVICE}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ p_key: key, p_n: n }),
  });
  return r.ok ? Number(await r.json()) : 0;
}

async function usageOf(a: Account) {
  const today = new Date().toISOString().slice(0, 10);
  const keys = [`free_remote:${a.id}`, `free_ai:${a.id}`];
  const rows = await rest(
    `desk_ai_usage?day=eq.${today}&device_id=in.(${keys.map((k) => `"${k}"`).join(",")})&select=device_id,requests`,
  );
  const used = (k: string) =>
    Array.isArray(rows) ? (rows.find((r) => r.device_id === k)?.requests ?? 0) : 0;
  const reset = new Date(`${today}T00:00:00Z`);
  reset.setUTCDate(reset.getUTCDate() + 1);
  return {
    unlimited: !billingEnabled() || entitlementOf(a).active,
    remote_used: Math.min(used(keys[0]), FREE.remoteMinutes),
    remote_limit: FREE.remoteMinutes,
    emma_used: Math.min(used(keys[1]), FREE.emma),
    emma_limit: FREE.emma,
    resets_at: reset.toISOString(),
  };
}

/// Pay as you go: with the switch on and a saved card, buy a 24-hour pass when the free allowance runs out.
async function autoPass(a: Account) {
  if (!a.auto_pass || !a.stripe_customer_id || !a.card_last4) return false;
  return (await chargePass(a)).ok;
}

async function chargePass(a: Account): Promise<{ ok: boolean; error?: string }> {
  if (!a.stripe_customer_id) return { ok: false, error: "no_card" };
  const cus = await stripe(`customers/${a.stripe_customer_id}`);
  const pm = cus.invoice_settings?.default_payment_method as string | null;
  if (!pm) return { ok: false, error: "no_card" };
  try {
    const pi = await stripe("payment_intents", {
      amount: String(PLANS.day.amount),
      currency: "usd",
      customer: a.stripe_customer_id,
      payment_method: pm,
      confirm: "true",
      off_session: "true",
      description: "Desk 24-hour pass, unlimited devices",
      "metadata[desk_account]": a.id,
      "metadata[desk_plan]": "day",
    });
    if (pi.status !== "succeeded") return { ok: false, error: "card_needs_action" };
    await fetch(`${SUPABASE_URL}/rest/v1/rpc/desk_credit_pass`, {
      method: "POST",
      headers: {
        apikey: SERVICE,
        Authorization: `Bearer ${SERVICE}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ p_session: pi.id, p_account: a.id }),
    });
    return { ok: true };
  } catch (e) {
    console.error("pass charge failed", e);
    return { ok: false, error: "card_declined" };
  }
}

/// Called once a minute while a free account is connected. Answers whether the session may go on.
async function usageTick(b: Record<string, unknown>) {
  let a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  if (!billingEnabled() || entitlementOf(a).active)
    return json({ ok: true, usage: await usageOf(a) });
  const minutes = Math.max(0, Math.min(5, Number(b.minutes ?? 1) || 0));
  const used = await usageAdd(`free_remote:${a.id}`, minutes);
  let bought = false;
  if (used > FREE.remoteMinutes) {
    bought = await autoPass(a);
    if (bought) a = (await rest(`desk_accounts?id=eq.${a.id}&select=*`))[0] as Account;
  }
  const usage = await usageOf(a);
  return json({
    ok: usage.unlimited || used <= FREE.remoteMinutes,
    bought_pass: bought,
    usage,
    entitlement: entitlementOf(a),
  });
}

/// One-tap 24-hour pass with the saved card; the app falls back to Checkout when this can't be done.
async function buyPass(b: Record<string, unknown>) {
  let a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  if (!billingEnabled()) return json({ error: "billing_not_configured" }, 503);
  const r = await chargePass(a);
  if (!r.ok) return json({ error: r.error ?? "card_declined" }, 402);
  a = (await rest(`desk_accounts?id=eq.${a.id}&select=*`))[0] as Account;
  return json({ entitlement: entitlementOf(a), usage: await usageOf(a), card: cardOf(a) });
}

/// Stripe-hosted page to add or change the saved card.
async function cardSetup(b: Record<string, unknown>) {
  const a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  if (!billingEnabled()) return json({ error: "billing_not_configured" }, 503);
  const customer = await ensureCustomer(a);
  const back = `${SUPABASE_URL}/functions/v1/desk-api?return=`;
  const session = await stripe("checkout/sessions", {
    mode: "setup",
    customer,
    currency: "usd",
    "payment_method_types[0]": "card",
    success_url: `${back}success`,
    cancel_url: `${back}cancel`,
  });
  await rest(`desk_accounts?id=eq.${a.id}`, "PATCH", { checked_at: null });
  return json({ url: session.url });
}

async function saveSettings(b: Record<string, unknown>) {
  const a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  const patch: Record<string, unknown> = {};
  if (typeof b.auto_pass === "boolean") patch.auto_pass = b.auto_pass;
  const rows = Object.keys(patch).length
    ? await rest(`desk_accounts?id=eq.${a.id}`, "PATCH", patch, "return=representation")
    : [a];
  return json({ card: cardOf(rows[0]) });
}

async function ensureCustomer(a: Account) {
  if (a.stripe_customer_id) return a.stripe_customer_id;
  const id = (
    await stripe("customers", { "metadata[desk_account]": a.id, description: "Desk account" })
  ).id as string;
  await rest(`desk_accounts?id=eq.${a.id}`, "PATCH", { stripe_customer_id: id });
  return id;
}

async function checkout(b: Record<string, unknown>) {
  const a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  if (!billingEnabled()) return json({ error: "billing_not_configured" }, 503);
  const plan = String(b.plan ?? "") as PlanKey;
  if (!(plan in PLANS)) return json({ error: "bad_plan" }, 400);
  const customer = await ensureCustomer(a);
  const back = `${SUPABASE_URL}/functions/v1/desk-api?return=`;
  const form: Record<string, string> = {
    customer,
    client_reference_id: a.id,
    "line_items[0][price]": await priceID(plan),
    "line_items[0][quantity]": "1",
    "metadata[desk_account]": a.id,
    "metadata[desk_plan]": plan,
    success_url: `${back}success`,
    cancel_url: `${back}cancel`,
  };
  if (plan === "day") {
    form.mode = "payment";
    form["payment_intent_data[description]"] = "Desk 24-hour pass, unlimited devices";
    // Keep the card for one-tap passes and pay as you go.
    form["payment_intent_data[setup_future_usage]"] = "off_session";
  } else {
    form.mode = "subscription";
    form["subscription_data[metadata][desk_account]"] = a.id;
    if (!a.trial_used) {
      // The card is taken up front and Stripe bills it automatically when the trial ends.
      form["subscription_data[trial_period_days]"] = String(TRIAL_DAYS);
      form.payment_method_collection = "always";
    }
    const promo = await currentPromo();
    if (promo) form["discounts[0][coupon]"] = await promoCoupon(promo.percent_off);
    else form.allow_promotion_codes = "true";
  }
  const session = await stripe("checkout/sessions", form);
  await rest(`desk_accounts?id=eq.${a.id}`, "PATCH", { checked_at: null });
  return json({ url: session.url });
}

async function portal(b: Record<string, unknown>) {
  const a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  if (!a.stripe_customer_id) return json({ error: "no_billing" }, 404);
  try {
    const s = await stripe("billing_portal/sessions", {
      customer: a.stripe_customer_id,
      return_url: `${SUPABASE_URL}/functions/v1/desk-api?return=cancel`,
    });
    return json({ url: s.url });
  } catch (e) {
    return json({ error: "portal_unavailable", detail: String(e).slice(0, 160) }, 502);
  }
}

async function linkCodeCreate(b: Record<string, unknown>) {
  const a = await authAccount(b);
  if (!a) return json({ error: "unauthorized" }, 401);
  const n = new Uint32Array(1);
  crypto.getRandomValues(n);
  const code = String(n[0] % 1_000_000).padStart(6, "0");
  const expires = new Date(Date.now() + 10 * 60_000).toISOString();
  await rest(`desk_link_codes?account_id=eq.${a.id}`, "DELETE");
  await rest("desk_link_codes", "POST", { code, account_id: a.id, expires_at: expires });
  return json({ code, expires_at: expires });
}

async function linkCodeRedeem(b: Record<string, unknown>) {
  const code = String(b.code ?? "").replace(/\D/g, "");
  if (code.length !== 6) return json({ error: "bad_code" }, 400);
  const device = String(b.device_id ?? "");
  if (device.length < 8 || !(await bump(`link:${device}`, 20)))
    return json({ error: "too_many_attempts" }, 429);
  const rows = await rest(`desk_link_codes?code=eq.${code}&select=account_id,expires_at`);
  if (!Array.isArray(rows) || !rows.length || Date.parse(rows[0].expires_at) < Date.now()) {
    return json({ error: "code_not_found" }, 404);
  }
  await rest(`desk_link_codes?code=eq.${code}`, "DELETE");
  const token = await newToken(rows[0].account_id, String(b.device_name ?? "iPhone"));
  return json({ account_id: rows[0].account_id, token });
}

// ---------- Release uploads ----------

async function releaseUpload(b: Record<string, unknown>) {
  const token = String(b.token ?? "");
  const rows = await rest("desk_release_auth?id=eq.1&select=token_sha256");
  if (
    !token ||
    !Array.isArray(rows) ||
    !rows.length ||
    rows[0].token_sha256 !== (await sha256(token))
  ) {
    return json({ error: "unauthorized" }, 401);
  }
  const name = String(b.name ?? "");
  if (!/^[A-Za-z0-9._-]{1,80}$/.test(name)) return json({ error: "bad_name" }, 400);
  const r = await fetch(`${SUPABASE_URL}/storage/v1/object/upload/sign/desk-downloads/${name}`, {
    method: "POST",
    headers: {
      apikey: SERVICE,
      Authorization: `Bearer ${SERVICE}`,
      "x-upsert": "true",
      "Content-Type": "application/json",
    },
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

async function bump(device: string, limit = DAILY_AI_LIMIT) {
  const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/desk_ai_bump`, {
    method: "POST",
    headers: {
      apikey: SERVICE,
      Authorization: `Bearer ${SERVICE}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ p_device: device, p_limit: limit }),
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
  if (!r.ok)
    throw new Error(
      `rest ${method} ${path.split("?")[0]} ${r.status}: ${(await r.text()).slice(0, 120)}`,
    );
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}
