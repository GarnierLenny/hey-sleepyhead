import { createSign } from "node:crypto";
import { connect } from "node:http2";

// Apple push. Off until the server has APNS_KEY_ID, APNS_TEAM_ID and APNS_KEY (the .p8 file's text, from the paid
// Developer Program). Every push wakes the app in the background (content-available) so it can set the alarm, and
// shows a line so the person knows something arrived.
const keyId = process.env.APNS_KEY_ID, teamId = process.env.APNS_TEAM_ID;
const key = process.env.APNS_KEY?.replace(/\\n/g, "\n");
const topic = "com.heysleepyhead.app";

let jwt: { token: string; at: number } | null = null;
function bearer() {
  // Apple wants the same token reused for up to an hour, and refuses one older than that.
  if (jwt && Date.now() - jwt.at < 50 * 60_000) return jwt.token;
  const b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString("base64url");
  const head = `${b64({ alg: "ES256", kid: keyId })}.${b64({ iss: teamId, iat: Math.floor(Date.now() / 1000) })}`;
  const sig = createSign("SHA256").update(head).sign({ key: key!, dsaEncoding: "ieee-p1363" }).toString("base64url");
  jwt = { token: `${head}.${sig}`, at: Date.now() };
  return jwt.token;
}

/** A notification: a bold title over its line. `quiet`: delivered without sound or lighting the screen, for news that
 *  shouldn't wake anyone (an alarm set at night) or that another push follows (they're up, then their clip). */
export type Note = { title: string; body: string; quiet?: boolean };

export async function push(deviceToken: string | null, env: string | null, note: Note, data: Record<string, string>) {
  if (!deviceToken || !keyId || !teamId || !key) return false;
  const host = env === "sandbox" ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com";
  const aps = note.quiet
    ? { alert: { title: note.title, body: note.body }, "interruption-level": "passive", "content-available": 1 }
    : { alert: { title: note.title, body: note.body }, sound: "default", "content-available": 1 };
  const payload = JSON.stringify({ aps, ...data });
  return new Promise<boolean>((resolve) => {
    const client = connect(host);
    client.on("error", (e) => { console.error("apns: connect failed", e); resolve(false); });
    const req = client.request({
      ":method": "POST", ":path": `/3/device/${deviceToken}`, authorization: `bearer ${bearer()}`,
      "apns-topic": topic, "apns-push-type": "alert", "apns-priority": "10",
    });
    let status = 0;
    req.on("response", (h) => { status = Number(h[":status"]); });
    req.on("data", (d) => { if (status !== 200) console.error("apns:", status, d.toString()); });
    req.on("end", () => { client.close(); resolve(status === 200); });
    req.on("error", (e) => { console.error("apns: request failed", e); client.close(); resolve(false); });
    req.end(payload);
  });
}
