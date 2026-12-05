// The sentence a sleeper must type, kept within the limits the app shows.
/** The sentence to type: one line, 40 characters and 3 emojis at most, or null. Counts what a person sees as one
 *  character (an emoji with its joiners and skin tone is one), so an emoji is never cut in half. */
export const MAX_SAY = 40, MAX_EMOJI = 3;
const graphemes = new Intl.Segmenter("en", { granularity: "grapheme" });
export function cleanSay(s: string) {
  // Control characters go; the joiners and selectors that build emojis stay.
  const flat = s.replace(/[\p{Cc}]/gu, " ").replace(/[\p{Cf}]/gu, (c) => (c === "\u200d" ? c : "")).replace(/\s+/g, " ").trim();
  let emoji = 0;
  const kept: string[] = [];
  for (const { segment } of graphemes.segment(flat)) {
    if (kept.length >= MAX_SAY) break;
    if (/\p{Extended_Pictographic}/u.test(segment) && ++emoji > MAX_EMOJI) continue;
    kept.push(segment);
  }
  return kept.join("").trim() || null;
}

/** One emoji (a flag, a family or a skin tone counts as one), else null. */
export function cleanFace(f: unknown): string | null {
  if (typeof f !== "string" || f.length > 32) return null;
  const parts = [...new Intl.Segmenter("en", { granularity: "grapheme" }).segment(f.trim())];
  return parts.length === 1 && /\p{Extended_Pictographic}|\p{Regional_Indicator}/u.test(parts[0].segment) ? parts[0].segment : null;
}

/** The keystrokes of a typed morning, sent with its clip so the app can replay the typing over it: at most 300,
 *  each at 0 to 60 seconds into the clip, its text 240 characters at most. A dare sends none (an empty list).
 *  Anything else is null, and the morning shows without them. */
export function cleanStrokes(raw: unknown): { at: number; text: string }[] | null {
  if (!Array.isArray(raw) || raw.length > 300) return null;
  const out: { at: number; text: string }[] = [];
  for (const s of raw) {
    const at = (s as { at?: unknown })?.at, text = (s as { text?: unknown })?.text;
    if (typeof at !== "number" || !Number.isFinite(at) || at < 0 || at > 60 || typeof text !== "string" || text.length > 240) return null;
    out.push({ at: Math.round(at * 100) / 100, text });
  }
  return out;
}

/** The x-strokes header: base64 of the keystrokes' JSON. Missing or broken: null. */
export function strokesHeader(h: string | null) {
  if (!h || h.length > 14_000) return null;
  try {
    return cleanStrokes(JSON.parse(Buffer.from(h, "base64").toString("utf8")));
  } catch {
    return null;
  }
}
