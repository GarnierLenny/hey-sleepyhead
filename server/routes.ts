import { randomInt, randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { auth, ensureTables, json, partnerOf, sql, type Member, type Window } from "./db.ts";
import { push } from "./apns.ts";
import { privacy, support } from "./pages.ts";
import { cleanFace, cleanSay, strokesHeader } from "./say.ts";

// The whole API. Every route but POST /pair needs `Authorization: Bearer <token>`.
//   POST /pair {name, tz, code?, windowSet?}
//                                   no code: a new pair and its 6-letter code; a code: join it (two people at most).
//                                   windowSet: false (1.0.1 build 3 on) when no wake-up time was picked yet.
//                                   DEMO42 is for Apple's reviewers: "Sam" has already set your alarm 2 minutes out.
//   GET /me                         everything the app shows, including the next alarm set for me (the phone needs
//                                   its time to schedule it; the app keeps it a surprise).
//   PUT /me {name?, tz?, schedule?, overrides?, winStart?, winEnd?, pushToken?, pushEnv?, face?}
//                                   schedule: Monday to Sunday, each {start, end} in minutes or null for a day off.
//                                   overrides: one-off mornings, [{date: "YYYY-MM-DD", minute | null}] (null: no alarm
//                                   that day), the coming week only. An alarm already set for me follows my new time.
//                                   face: one emoji, or null for your initial (a photo goes through POST /face).
//   POST /face                      body: your photo (.jpg, square, small). Your face is that photo from now on.
//   GET /face?of=me|partner         that face's photo, when it is one.
//                                   winStart/winEnd (older apps) set the same window on every day.
//   DELETE /me                      unpair and erase both people and everything they sent (Apple requires it).
//   POST /demo                      demo pairs only: Sam's alarm, again, 2 minutes from now (the app calls it once
//                                   alarms are allowed, so a reviewer never misses it).
//   POST /alarm?fireAt=<ISO>&say=&dare=1
//                                   body: the voice (.caf). Sets my partner's next alarm, inside that day's window. `say`
//                                   is optional: a sentence they must type before the alarm stops coming back (40
//                                   characters and 3 emojis at most). With dare=1 it's a dare instead: something they
//                                   do on camera, filmed, before it stops coming back.
//   POST /done?alarmId=             I typed the sentence (or did the dare) of that alarm: tells whoever set it.
//   GET /alarm?id=                  the voice, for the two of them.
//   POST /reply?alarmId=            body: the reply clip (.mp4), header x-strokes: base64 JSON of the keystrokes
//                                   ([{at, text}], [] for a dare). Goes to whoever recorded that alarm.
//   GET /reply?id=                  the clip, for the two of them.
//   POST /reaction?replyId=&emoji=  my reaction to a reply sent to me (one emoji, or empty to take it back): tells them.
//   POST /ping?at=<ISO>             I wake at `at` (my next morning) and nothing is set for it yet: asks my partner to
//                                   record it, once per morning.
//   GET /replies?before=<ISO>       our mornings: replies sent both ways, newest first, 60 at a time (before: the oldest
//                                   one the phone has, for the 60 after it), each with when its alarm rang, fromMe
//                                   (my own face) or not (theirs), and the sentence typed or the dare done (say).

type Handler = (req: Request) => Promise<Response>;

// The reviewer's wake-up time is the demo alarm's minute, every day: Home's "Sam wakes you at" matches its countdown.
const demoSchedule = (tz: string, at: Date) => {
  const minute = minuteIn(tz, at);
  return Array(7).fill({ start: minute, end: minute });
};

const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ"; // no I or O, they read as 1 and 0
const DEMO = "DEMO42";
const DEMO_SAY = "I'm up, I promise";
const MAX_AUDIO = 1_500_000, MAX_VIDEO = 10_000_000, MAX_PHOTO = 400_000;
const demoVoice = readFileSync(new URL("./demo.caf", import.meta.url)); // Sam's voice: macOS `say`, Samantha

const cleanName = (n: unknown) =>
  typeof n === "string" ? n.replace(/[^\p{L}\p{N} .'-]/gu, "").replace(/\s+/g, " ").trim().slice(0, 24) || null : null;
function validTz(tz: unknown): tz is string {
  if (typeof tz !== "string") return false;
  try { new Intl.DateTimeFormat("en", { timeZone: tz }); return true; } catch { return false; }
}
function minuteIn(tz: string, d: Date) {
  const [h, m] = new Intl.DateTimeFormat("en-GB", { timeZone: tz, hour: "2-digit", minute: "2-digit", hourCycle: "h23" })
    .format(d).split(":").map(Number);
  return h * 60 + m;
}
const WEEKDAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
/** 0 for Monday … 6 for Sunday, on that date in `tz`. */
const weekdayIn = (tz: string, d: Date) =>
  WEEKDAYS.indexOf(new Intl.DateTimeFormat("en-GB", { timeZone: tz, weekday: "short" }).format(d));

/** Every day's window: the stored schedule, or the single window on all seven days. */
const scheduleOf = (m: Member): (Window | null)[] =>
  Array.isArray(m.schedule) && m.schedule.length === 7 ? m.schedule : Array(7).fill({ start: m.win_start, end: m.win_end });

const ymdIn = (tz: string, d: Date) => new Intl.DateTimeFormat("en-CA", { timeZone: tz }).format(d);

/** "today", "tomorrow" or the weekday ("Monday"), for that date in `tz`. */
function dayWord(tz: string, d: Date) {
  if (ymdIn(tz, d) === ymdIn(tz, new Date())) return "today";
  if (ymdIn(tz, d) === ymdIn(tz, new Date(Date.now() + 86_400_000))) return "tomorrow";
  return new Intl.DateTimeFormat("en-US", { timeZone: tz, weekday: "long" }).format(d);
}
const clock = (minute: number) => `${Math.floor(minute / 60)}:${String(minute % 60).padStart(2, "0")}`;
/** "tomorrow", or "on Monday". */
const onDay = (tz: string, d: Date) => { const w = dayWord(tz, d); return w === "today" || w === "tomorrow" ? w : `on ${w}`; };

/** That morning's window: a one-off for its date, else the weekday's. Null: nothing rings. */
function windowOn(m: Member, d: Date): Window | null {
  const date = ymdIn(m.tz, d);
  const once = (m.overrides ?? []).find((o) => o.date === date);
  if (once) return once.minute === null ? null : { start: once.minute, end: once.minute };
  return scheduleOf(m)[weekdayIn(m.tz, d)];
}

/** One-offs from today to 8 days out, one per date, or undefined if any is malformed. */
function cleanOverrides(v: unknown, tz: string): Member["overrides"] | undefined {
  if (!Array.isArray(v) || v.length > 7) return undefined;
  const today = ymdIn(tz, new Date()), last = ymdIn(tz, new Date(Date.now() + 8 * 86_400_000));
  const kept = new Map<string, number | null>();
  for (const o of v) {
    const { date, minute } = (o ?? {}) as Record<string, unknown>;
    if (typeof date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return undefined;
    if (minute !== null && !(Number.isInteger(minute) && (minute as number) >= 0 && (minute as number) < 1440)) return undefined;
    if (date >= today && date <= last) kept.set(date, minute as number | null);
  }
  return [...kept].map(([date, minute]) => ({ date, minute }));
}

/** A valid day, or undefined. Since 1.0.1 it rings at one time: a range an older app sends becomes its end minute. */
function cleanWindow(w: unknown): Window | undefined {
  if (w === null || typeof w !== "object") return undefined;
  const { start, end } = w as Record<string, unknown>;
  const ok = (v: unknown): v is number => Number.isInteger(v) && (v as number) >= 0 && (v as number) < 1440;
  if (!ok(start) || !ok(end) || end < start || end - start > 180) return undefined;
  return { start: end, end };
}
const param = (req: Request, name: string) => new URL(req.url).searchParams.get(name) ?? "";


/** Wraps a route that needs a member; database errors become a 502 with the route's name in the log. */
const authed = (name: string, fn: (req: Request, me: Member) => Promise<Response>): Handler => async (req) => {
  const me = await auth(req).catch((e) => { console.error(`${name}: auth failed`, e); return null; });
  if (!me) return json({ code: "unauthorized" }, 401);
  try { return await fn(req, me); } catch (e) { console.error(`${name} failed`, e); return json({ code: "failed" }, 502); }
};

async function pair(req: Request) {
  const b = await req.json().catch(() => ({}));
  const name = cleanName(b.name), tz = b.tz;
  const windowSet = b.windowSet !== false; // older apps pick it right after pairing
  const code = typeof b.code === "string" ? b.code.trim().toUpperCase() : null;
  if (!name || !validTz(tz) || (code !== null && !/^[A-Z0-9]{6}$/.test(code))) return json({ code: "bad_request" }, 400);
  try {
    await ensureTables();
    const me = { id: randomUUID(), token: randomUUID() };

    if (code === DEMO) {
      const pairId = randomUUID(), sam = randomUUID();
      await sql`insert into pairs (id, code, demo) values (${pairId}, ${"D" + randomUUID().slice(0, 8)}, true)`;
      // Sam only records: every day off, so the reviewer's Home is their own alarm counting down, not Sam's to record.
      await sql`insert into members (id, pair_id, token, name, tz, schedule)
        values (${sam}, ${pairId}, ${randomUUID()}, 'Sam', 'Europe/Paris', ${sql.json([null, null, null, null, null, null, null])})`;
      const fireAt = new Date(Date.now() + 2 * 60_000);
      await sql`insert into members (id, pair_id, token, name, tz, schedule)
        values (${me.id}, ${pairId}, ${me.token}, ${name}, ${tz}, ${sql.json(demoSchedule(tz, fireAt))})`;
      await sql`insert into alarms (id, pair_id, from_member, to_member, fire_at, say)
        values (${randomUUID()}, ${pairId}, ${sam}, ${me.id}, ${fireAt}, ${DEMO_SAY})`; // no audio: Sam's sample
      return json({ memberId: me.id, token: me.token, code: DEMO });
    }

    if (code) {
      const [p] = await sql`select p.id, count(m.id)::int as n from pairs p left join members m on m.pair_id = p.id
        where p.code = ${code} group by p.id`;
      if (!p) return json({ code: "no_such_code" }, 404);
      if (p.n >= 2) return json({ code: "pair_full" }, 409);
      await sql`insert into members (id, pair_id, token, name, tz, window_set) values (${me.id}, ${p.id}, ${me.token}, ${name}, ${tz}, ${windowSet})`;
      const [starter] = await sql`select push_token, push_env from members where pair_id = ${p.id} and id <> ${me.id}`;
      await push(starter?.push_token ?? null, starter?.push_env ?? null,
        { title: `🎉 ${name} joined`, body: "Your mornings are theirs now 💜" }, { kind: "joined" });
      return json({ memberId: me.id, token: me.token, code });
    }

    for (let tries = 0; tries < 5; tries++) {
      const fresh = Array.from({ length: 6 }, () => LETTERS[randomInt(LETTERS.length)]).join("");
      const pairId = randomUUID();
      const [made] = await sql`insert into pairs (id, code) values (${pairId}, ${fresh}) on conflict (code) do nothing returning id`;
      if (!made) continue;
      await sql`insert into members (id, pair_id, token, name, tz, window_set) values (${me.id}, ${pairId}, ${me.token}, ${name}, ${tz}, ${windowSet})`;
      return json({ memberId: me.id, token: me.token, code: fresh });
    }
    return json({ code: "failed" }, 502);
  } catch (e) {
    console.error("pair failed", e);
    return json({ code: "failed" }, 502);
  }
}

const window = (m: Member) => ({ start: m.win_start, end: m.win_end });
const person = (m: Member) => ({
  name: m.name, tz: m.tz, window: window(m), schedule: scheduleOf(m), windowSet: m.window_set, face: m.face,
  pingedAt: m.pinged_at, pingedFor: m.pinged_for, overrides: m.overrides ?? [],
});

const getMe = authed("me", async (_req, me) => {
  const partner = await partnerOf(me);
  const [p] = await sql`select code, demo, plus from pairs where id = ${me.pair_id}`;
  const [incoming] = await sql`select id, fire_at as "fireAt", say, dare from alarms
    where to_member = ${me.id} and fire_at > now() - interval '30 minutes' order by created desc limit 1`;
  const [sent] = await sql`select id, fire_at as "fireAt", say, dare, done_at as "doneAt" from alarms
    where from_member = ${me.id} and fire_at > now() - interval '12 hours' order by created desc limit 1`;
  const [reply] = await sql`select id, alarm_id as "alarmId", created from replies
    where to_member = ${me.id} order by created desc limit 1`;
  return json({
    me: { id: me.id, ...person(me) },
    partner: partner ? person(partner) : null,
    code: p && !p.demo ? p.code : null,
    demo: Boolean(p?.demo),
    plus: Boolean(p?.plus),
    incoming: incoming ?? null, sent: sent ?? null, reply: reply ?? null,
  });
});

const putMe = authed("update", async (req, me) => {
  const b = await req.json().catch(() => ({}));
  const minute = (v: unknown) => (Number.isInteger(v) && (v as number) >= 0 && (v as number) < 1440 ? (v as number) : null);
  let start = b.winStart === undefined ? me.win_start : minute(b.winStart);
  let end = b.winEnd === undefined ? me.win_end : minute(b.winEnd);
  // The window can't wrap midnight and lasts 0 to 3 hours.
  if (start === null || end === null || end < start || end - start > 180) return json({ code: "bad_window" }, 400);
  start = end; // one time, not a range (an older app still sends the half hour before)
  // A schedule: seven days, each a window or off. An older app's single window means the same every day.
  let schedule = b.winStart !== undefined || b.winEnd !== undefined ? null : me.schedule;
  if (b.schedule !== undefined) {
    if (!Array.isArray(b.schedule) || b.schedule.length !== 7) return json({ code: "bad_window" }, 400);
    const days = b.schedule.map((d: unknown) => (d === null ? null : cleanWindow(d)));
    if (days.includes(undefined)) return json({ code: "bad_window" }, 400);
    schedule = days as (Window | null)[];
    // Older apps read one window: the first day that rings.
    const first = schedule.find((d) => d !== null);
    if (first) ({ start, end } = first);
  }
  const name = cleanName(b.name) ?? me.name;
  const tz = validTz(b.tz) ? b.tz : me.tz;
  const pushToken = typeof b.pushToken === "string" && /^[0-9a-f]{64,200}$/i.test(b.pushToken) ? b.pushToken : me.push_token;
  const pushEnv = b.pushEnv === "sandbox" || b.pushEnv === "production" ? b.pushEnv : me.push_env;
  // An emoji face replaces a photo; null goes back to the initial.
  const face = b.face === undefined ? me.face : b.face === null ? null : cleanFace(b.face);
  if (b.face != null && face === null) return json({ code: "bad_face" }, 400);
  const overrides = b.overrides === undefined ? me.overrides : cleanOverrides(b.overrides, tz);
  if (overrides === undefined) return json({ code: "bad_window" }, 400);
  // Any window sent counts as picked.
  const picked = b.schedule !== undefined || b.winStart !== undefined || b.winEnd !== undefined;
  await sql`update members set name = ${name}, tz = ${tz}, win_start = ${start}, win_end = ${end},
    schedule = ${schedule === null ? null : sql.json(schedule)}, push_token = ${pushToken}, push_env = ${pushEnv},
    window_set = ${me.window_set || picked}, face = ${face}, overrides = ${overrides === null ? null : sql.json(overrides)}
    where id = ${me.id}`;
  await followMyTime(me.id);
  if (face !== me.face && !face?.startsWith("photo:")) await sql`delete from faces where member_id = ${me.id}`;
  if (b.plus === true) await sql`update pairs set plus = true where id = ${me.pair_id}`;
  // Nobody to wake on an all-off week: the one who only records doesn't make the other wait.
  const wakes = schedule ? schedule.some((d) => d !== null) : start !== null;
  if (picked && !me.window_set && wakes) {
    // Their person was waiting for this to set the first alarm.
    const partner = await partnerOf(me);
    if (partner) {
      await push(partner.push_token, partner.push_env,
        { title: `⏰ ${name} picked a wake-up time`, body: "Record their first alarm 🤫" }, { kind: "window" });
    }
  }
  return json({ ok: true });
});

/** The alarm set for me follows my time: moved (with a new id, so phones set it again), or gone on a morning now off.
 *  A move into the past (changed during that very morning) leaves it where it was. Whoever recorded it is told, quietly. */
async function followMyTime(memberId: string) {
  const [me] = (await sql`select * from members where id = ${memberId}`) as unknown as Member[];
  const [pending] = await sql`select id, fire_at, from_member from alarms
    where to_member = ${memberId} and fire_at > now() + interval '1 minute'`;
  if (!me || !pending) return;
  const fire = new Date(pending.fire_at);
  const day = windowOn(me, fire);
  const tell = async (note: { title: string; body: string }) => {
    const [to] = await sql`select push_token, push_env from members where id = ${pending.from_member}`;
    await push(to?.push_token ?? null, to?.push_env ?? null, { ...note, quiet: true }, { kind: "alarm" });
  };
  if (!day) {
    await sql`delete from alarms where id = ${pending.id}`;
    await tell({ title: `😴 ${me.name} is sleeping in ${onDay(me.tz, fire)}`, body: "Your alarm for them is off" });
    return;
  }
  const moved = new Date(+fire + (day.end - minuteIn(me.tz, fire)) * 60_000);
  if (+moved !== +fire && +moved > Date.now() + 60_000) {
    await sql`update alarms set id = ${randomUUID()}, fire_at = ${moved} where id = ${pending.id}`;
    await tell({ title: `⏰ ${me.name} moved ${dayWord(me.tz, fire)} to ${clock(day.end)}`, body: "Your alarm moves with it 🤫" });
  }
}

const sendFace = authed("face", async (req, me) => {
  const photo = Buffer.from(await req.arrayBuffer());
  // A JPEG, from the app's own square crop.
  if (photo.length < 500 || photo.length > MAX_PHOTO || photo[0] !== 0xff || photo[1] !== 0xd8) return json({ code: "bad_request" }, 400);
  const face = `photo:${randomUUID().slice(0, 8)}`; // a new version: phones fetch it again
  await sql`insert into faces (member_id, photo) values (${me.id}, ${photo}) on conflict (member_id) do update set photo = excluded.photo`;
  await sql`update members set face = ${face} where id = ${me.id}`;
  return json({ face });
});

const getFace = authed("face", async (req, me) => {
  const who = param(req, "of") === "partner" ? await partnerOf(me) : me;
  const [f] = who ? await sql`select photo from faces where member_id = ${who.id}` : [];
  if (!f) return json({ code: "not_found" }, 404);
  return new Response(f.photo, { headers: { "content-type": "image/jpeg" } });
});

const deleteMe = authed("delete", async (_req, me) => {
  await sql`delete from pairs where id = ${me.pair_id}`; // cascades to members, alarms, replies
  return json({ ok: true });
});

const sendAlarm = authed("alarm", async (req, me) => {
  const fireAt = new Date(param(req, "fireAt"));
  const audio = Buffer.from(await req.arrayBuffer());
  if (isNaN(+fireAt) || audio.length < 1000 || audio.length > MAX_AUDIO) return json({ code: "bad_request" }, 400);
  const lead = +fireAt - Date.now();
  // Up to a week ahead: their next morning can be after a weekend off.
  if (lead < 60_000 || lead > 8 * 24 * 3600_000) return json({ code: "bad_time" }, 400);
  const partner = await partnerOf(me);
  if (!partner) return json({ code: "no_partner" }, 409);
  if (!partner.window_set) return json({ code: "no_window" }, 409);
  const at = minuteIn(partner.tz, fireAt);
  const day = windowOn(partner, fireAt);
  if (!day) return json({ code: "day_off" }, 400);
  if (at < day.start || at > day.end) return json({ code: "outside_window" }, 400);
  const id = randomUUID();
  const say = cleanSay(param(req, "say"));
  const dare = say !== null && param(req, "dare") === "1"; // a dare needs its words
  await sql`delete from alarms where from_member = ${me.id} and fire_at > now()`; // one pending alarm per sender
  await sql`insert into alarms (id, pair_id, from_member, to_member, fire_at, audio, say, dare)
    values (${id}, ${me.pair_id}, ${me.id}, ${partner.id}, ${fireAt}, ${audio}, ${say}, ${dare})`;
  // Quiet: they may be asleep already.
  await push(partner.push_token, partner.push_env,
    { title: "🤫 Your next alarm is in", body: `${me.name} recorded it. Sleep tight 🌙`, quiet: true }, { kind: "alarm", id });
  return json({ id, fireAt });
});

const done = authed("done", async (req, me) => {
  const [a] = await sql`update alarms set done_at = now()
    where id = ${param(req, "alarmId")} and to_member = ${me.id} and done_at is null returning from_member, dare`;
  if (!a) return json({ ok: true }); // already told, or not theirs: nothing to do
  const [to] = await sql`select push_token, push_env from members where id = ${a.from_member}`;
  // Quiet: their clip follows in a minute, and that one rings.
  const title = a.dare ? `💃 ${me.name} did your dare` : `✅ ${me.name} typed it`;
  await push(to?.push_token ?? null, to?.push_env ?? null, { title, body: "They're up ☀️", quiet: true }, { kind: "done" });
  return json({ ok: true });
});

const demo = authed("demo", async (_req, me) => {
  const [p] = await sql`select demo from pairs where id = ${me.pair_id}`;
  const sam = await partnerOf(me);
  if (!p?.demo || !sam) return json({ code: "not_demo" }, 409);
  const fireAt = new Date(Date.now() + 2 * 60_000);
  await sql`delete from alarms where to_member = ${me.id} and fire_at > now() - interval '30 minutes'`;
  await sql`update members set schedule = ${sql.json(demoSchedule(me.tz, fireAt))} where id = ${me.id}`;
  await sql`insert into alarms (id, pair_id, from_member, to_member, fire_at, say)
    values (${randomUUID()}, ${me.pair_id}, ${sam.id}, ${me.id}, ${fireAt}, ${DEMO_SAY})`;
  return json({ ok: true });
});

const getAlarm = authed("voice", async (req, me) => {
  const [a] = await sql`select audio from alarms where id = ${param(req, "id")} and (to_member = ${me.id} or from_member = ${me.id})`;
  if (!a) return json({ code: "not_found" }, 404);
  return new Response(a.audio ?? demoVoice, { headers: { "content-type": "audio/x-caf" } });
});

const sendReply = authed("reply", async (req, me) => {
  const video = Buffer.from(await req.arrayBuffer());
  if (video.length < 1000 || video.length > MAX_VIDEO) return json({ code: "bad_request" }, 400);
  const alarmId = param(req, "alarmId");
  const [a] = await sql`select from_member from alarms where id = ${alarmId} and to_member = ${me.id}`;
  if (!a) return json({ code: "not_found" }, 404);
  const id = randomUUID();
  // Since 1.1 the words aren't drawn into the clip: the app replays the typing from these. Older apps send none.
  const strokes = strokesHeader(req.headers.get("x-strokes"));
  await sql`insert into replies (id, pair_id, alarm_id, from_member, to_member, video, strokes)
    values (${id}, ${me.pair_id}, ${alarmId}, ${me.id}, ${a.from_member}, ${video}, ${strokes === null ? null : sql.json(strokes)})`;
  const [to] = await sql`select push_token, push_env from members where id = ${a.from_member}`;
  await push(to?.push_token ?? null, to?.push_env ?? null, { title: `☀️ ${me.name} is up`, body: "Watch their morning 🎬" }, { kind: "reply", id });
  return json({ id });
});
const ping = authed("ping", async (req, me) => {
  const at = new Date(param(req, "at"));
  const lead = +at - Date.now();
  if (isNaN(+at) || lead < 0 || lead > 8 * 24 * 3600_000) return json({ code: "bad_time" }, 400);
  // It has to be one of my mornings, at my time.
  const day = windowOn(me, at);
  if (!day || minuteIn(me.tz, at) !== day.end) return json({ code: "bad_time" }, 400);
  const partner = await partnerOf(me);
  if (!partner) return json({ code: "no_partner" }, 409);
  const [set] = await sql`select 1 from alarms where to_member = ${me.id} and fire_at > now()`;
  if (set) return json({ code: "already_set" }, 409);
  // One ping a morning (by its date: moving its time doesn't make room for another).
  if (me.pinged_for && ymdIn(me.tz, new Date(me.pinged_for)) === ymdIn(me.tz, at)) return json({ code: "already_pinged" }, 409);
  const [first] = await sql`update members set pinged_at = now(), pinged_for = ${at} where id = ${me.id} returning pinged_at as "pingedAt"`;
  await push(partner.push_token, partner.push_env,
    { title: `👋 ${me.name} is waiting for their alarm`, body: `They wake at ${clock(day.end)} ${onDay(me.tz, at)}. Your voice, 30 seconds 🎙️🤫` },
    { kind: "ping" });
  return json(first);
});

const listReplies = authed("replies", async (req, me) => {
  const before = new Date(param(req, "before"));
  const older = isNaN(+before) ? sql`` : sql`and r.created < ${before}`;
  const replies = await sql`select r.id, r.alarm_id as "alarmId", r.created, a.fire_at as "fireAt",
      r.from_member = ${me.id} as "fromMe", r.reaction, coalesce(a.dare, false) as dare, a.say, r.strokes
    from replies r left join alarms a on a.id = r.alarm_id
    where (r.to_member = ${me.id} or r.from_member = ${me.id}) ${older} order by r.created desc limit 60`;
  return json({ replies });
});

// One emoji (a short grapheme cluster, flags and skin tones included), at most 16 UTF-16 units.
const cleanEmoji = (v: string) => {
  const t = v.trim();
  if (t === "") return "";
  return t.length <= 16 && /^\p{Extended_Pictographic}/u.test(t) && [...new Intl.Segmenter().segment(t)].length === 1 ? t : null;
};

const react = authed("reaction", async (req, me) => {
  const emoji = cleanEmoji(param(req, "emoji"));
  if (emoji === null) return json({ code: "bad_request" }, 400);
  const [before] = await sql`select reaction from replies where id = ${param(req, "replyId")} and to_member = ${me.id}`;
  const [r] = await sql`update replies set reaction = ${emoji || null}
    where id = ${param(req, "replyId")} and to_member = ${me.id} returning from_member, alarm_id`;
  if (!r) return json({ code: "not_found" }, 404);
  // Only the first reaction tells them: changing it later is quiet (it still shows on their clip).
  if (emoji && !before?.reaction) {
    const [a] = await sql`select dare from alarms where id = ${r.alarm_id}`;
    const [to] = await sql`select push_token, push_env from members where id = ${r.from_member}`;
    await push(to?.push_token ?? null, to?.push_env ?? null,
      { title: `${emoji} ${me.name} reacted`, body: a?.dare ? "To your dare 💃" : "To your morning" }, { kind: "reaction" });
  }
  return json({ ok: true });
});

const getReply = authed("clip", async (req, me) => {
  const [r] = await sql`select video from replies where id = ${param(req, "id")} and (to_member = ${me.id} or from_member = ${me.id})`;
  if (!r) return json({ code: "not_found" }, 404);
  return new Response(r.video, { headers: { "content-type": "video/mp4" } });
});

export const routes: Record<string, Handler> = {
  "GET /": async () => json({ ok: true }),
  "GET /privacy": privacy,
  "GET /support": support,
  "POST /pair": pair,
  "GET /me": getMe,
  "PUT /me": putMe,
  "DELETE /me": deleteMe,
  "POST /face": sendFace,
  "GET /face": getFace,
  "POST /alarm": sendAlarm,
  "GET /alarm": getAlarm,
  "POST /done": done,
  "POST /demo": demo,
  "POST /reply": sendReply,
  "GET /reply": getReply,
  "GET /replies": listReplies,
  "POST /reaction": react,
  "POST /ping": ping,
};
