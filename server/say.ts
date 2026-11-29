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
