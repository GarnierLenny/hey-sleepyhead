// node server/say.check.ts — the sentence rules, without a database.
import assert from "node:assert/strict";
import { cleanFace, cleanSay, cleanStrokes, strokesHeader } from "./say.ts";

assert.equal(cleanSay("  I'm up,\n I   promise  "), "I'm up, I promise");
assert.equal(cleanSay(""), null);
assert.equal(cleanSay("x".repeat(80))?.length, 40);
assert.equal(cleanSay("Good morning sunshine ☀️"), "Good morning sunshine ☀️");
assert.equal(cleanSay("Love 👩‍❤️‍👨 you"), "Love 👩‍❤️‍👨 you"); // a joined emoji survives whole
assert.equal(cleanSay("👍🏽👍🏽👍🏽👍🏽 ok"), "👍🏽👍🏽👍🏽 ok"); // a 4th emoji is dropped
assert.equal([...new Intl.Segmenter().segment(cleanSay("a".repeat(39) + "🛏️🛏️")!)].length, 40); // never half an emoji
assert.equal(cleanSay("bad\u0007bell"), "bad bell");
// A face: one emoji, however many code points it takes.
assert.equal(cleanFace("🐻"), "🐻");
assert.equal(cleanFace(" 🇫🇷 "), "🇫🇷");
assert.equal(cleanFace("👩‍❤️‍👨"), "👩‍❤️‍👨");
assert.equal(cleanFace("👍🏽"), "👍🏽");
assert.equal(cleanFace("🐻🐸"), null);
assert.equal(cleanFace("ab"), null);
assert.equal(cleanFace("photo:1234"), null); // can't pass for a photo
assert.equal(cleanFace(42), null);
console.log("say.check: ok");

// Keystrokes
const typing = [{ at: 0.5, text: "G" }, { at: 1.234, text: "Go" }, { at: 2, text: "Goo👍🏽" }];
assert.deepEqual(cleanStrokes(typing), [{ at: 0.5, text: "G" }, { at: 1.23, text: "Go" }, { at: 2, text: "Goo👍🏽" }]);
assert.deepEqual(cleanStrokes([]), []); // a dare
assert.equal(cleanStrokes([{ at: -1, text: "a" }]), null);
assert.equal(cleanStrokes([{ at: 61, text: "a" }]), null);
assert.equal(cleanStrokes([{ at: 1, text: 3 }]), null);
assert.equal(cleanStrokes([{ at: 1, text: "x".repeat(241) }]), null);
assert.equal(cleanStrokes("nope"), null);
assert.deepEqual(strokesHeader(Buffer.from(JSON.stringify(typing)).toString("base64"))?.length, 3);
assert.equal(strokesHeader("%%%"), null);
assert.equal(strokesHeader(null), null);
