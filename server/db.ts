import postgres from "postgres";

// Hey Sleepyhead's data: two people pair with a 6-letter code, each records the other's next alarm and picks its
// minute inside the other's wake window. A member is a random token the app keeps; the only thing typed is a first
// name. Voices and reply clips are stored as bytes (a 30 s voice is ~700 KB, a 20 s clip a few MB).
// ponytail: media in Postgres and no expiry; move to object storage and delete after 30 days once there are real users.
const url = process.env.DATABASE_URL;
if (!url) throw new Error("DATABASE_URL is not set");
export const sql = postgres(url, { max: 5, ssl: /localhost|127\.0\.0\.1|railway\.internal/.test(url) ? false : "require" });

/** A wake window in minutes after midnight, in that person's time zone. */
export type Window = { start: number; end: number };

export type Member = {
  id: string; pair_id: string; token: string; name: string; tz: string;
  win_start: number; win_end: number; push_token: string | null; push_env: string | null;
  /** Monday to Sunday, a window or null for a day off. Null as a whole: every day uses win_start/win_end. */
  schedule: (Window | null)[] | null;
  /** They picked a wake-up time. False only for people who joined from 1.0.2 on and haven't yet: nothing can be
   *  set for them until they do. */
  window_set: boolean;
  /** Their face: an emoji, "photo:<version>" (the picture is in `faces`), or null for their initial. */
  face: string | null;
  /** Their last ping (POST /ping): when they asked, and for which morning (its alarm time). */
  pinged_at: Date | null;
  pinged_for: Date | null;
  /** One-off mornings, by date in their time zone: another time, or null for no alarm that day. */
  overrides: { date: string; minute: number | null }[] | null;
};

let ready: Promise<unknown> | null = null;
export function ensureTables() {
  ready ??= sql.unsafe(`
    create table if not exists pairs (id text primary key, code text unique not null, demo boolean not null default false,
      created timestamptz not null default now());
    create table if not exists members (id text primary key, pair_id text not null references pairs(id) on delete cascade,
      token text unique not null, name text not null, tz text not null, win_start int not null default 360, win_end int not null default 390,
      push_token text, push_env text, created timestamptz not null default now());
    create table if not exists alarms (id text primary key, pair_id text not null references pairs(id) on delete cascade,
      from_member text not null, to_member text not null, fire_at timestamptz not null, audio bytea,
      created timestamptz not null default now());
    create table if not exists replies (id text primary key, pair_id text not null references pairs(id) on delete cascade,
      alarm_id text not null, from_member text not null, to_member text not null, video bytea not null,
      created timestamptz not null default now());
    alter table alarms add column if not exists say text;
    alter table alarms add column if not exists done_at timestamptz;
    alter table members add column if not exists schedule jsonb;
    alter table alarms add column if not exists dare boolean not null default false;
    alter table members add column if not exists window_set boolean not null default true;
    alter table replies add column if not exists reaction text;
    alter table replies add column if not exists strokes jsonb;
    alter table pairs add column if not exists plus boolean not null default false;
    alter table members add column if not exists face text;
    alter table members add column if not exists pinged_at timestamptz;
    alter table members add column if not exists pinged_for timestamptz;
    alter table members add column if not exists overrides jsonb;
    create table if not exists faces (member_id text primary key references members(id) on delete cascade, photo bytea not null);
    -- Since 1.0.1 an alarm rings at one time, not a secret minute in a range: every window is its end minute.
    alter table members alter column win_start set default 390;
    update members set win_start = win_end where win_start <> win_end;
    update members set schedule = (
      select jsonb_agg(case when jsonb_typeof(d) = 'object' then jsonb_build_object('start', d->'end', 'end', d->'end') else d end order by i)
      from jsonb_array_elements(schedule) with ordinality as t(d, i))
    where schedule is not null
      and exists (select 1 from jsonb_array_elements(schedule) d where jsonb_typeof(d) = 'object' and d->'start' <> d->'end')`)
    .catch((e) => { ready = null; throw e; }); // a failed create retries on the next call
  return ready;
}

/** The member behind `Authorization: Bearer <token>`, or null. */
export async function auth(req: Request): Promise<Member | null> {
  const token = req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (!/^[0-9a-f-]{36}$/i.test(token)) return null;
  await ensureTables();
  const [m] = (await sql`select * from members where token = ${token}`) as unknown as Member[];
  return m ?? null;
}

export async function partnerOf(me: Member): Promise<Member | null> {
  const [p] = (await sql`select * from members where pair_id = ${me.pair_id} and id <> ${me.id}`) as unknown as Member[];
  return p ?? null;
}

export const json = (body: unknown, status = 200) => Response.json(body, { status });
