// node server/say.check.ts — the sentence rules, without a database.
import assert from "node:assert/strict";
import { cleanSay } from "./say.ts";

assert.equal(cleanSay("  I'm up,\n I   promise  "), "I'm up, I promise");
assert.equal(cleanSay(""), null);
assert.equal(cleanSay("x".repeat(80))?.length, 40);
assert.equal(cleanSay("Good morning sunshine ☀️"), "Good morning sunshine ☀️");
assert.equal(cleanSay("Love 👩‍❤️‍👨 you"), "Love 👩‍❤️‍👨 you"); // a joined emoji survives whole
assert.equal(cleanSay("👍🏽👍🏽👍🏽👍🏽 ok"), "👍🏽👍🏽👍🏽 ok"); // a 4th emoji is dropped
assert.equal([...new Intl.Segmenter().segment(cleanSay("a".repeat(39) + "🛏️🛏️")!)].length, 40); // never half an emoji
assert.equal(cleanSay("bad\u0007bell"), "bad bell");
console.log("say.check: ok");
