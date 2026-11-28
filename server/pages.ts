// The two public pages Apple asks for: /privacy and /support. The contact address comes from the CONTACT_EMAIL
// variable on Railway, so it isn't in the repo.
const contact = () => {
  const email = process.env.CONTACT_EMAIL;
  return email ? `<a href="mailto:${email}">${email}</a>` : "the address on the App Store page";
};

const page = (title: string, body: string) => new Response(`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title} · Hey Sleepyhead</title>
<style>
  :root { color-scheme: light dark; --ink: #1d1a24; --soft: #6b6575; --accent: #f28c28; --bg: #fffaf4; }
  @media (prefers-color-scheme: dark) { :root { --ink: #f3eee8; --soft: #a59fae; --bg: #17151c; } }
  body { margin: 0; background: var(--bg); color: var(--ink); font: 17px/1.6 -apple-system, system-ui, sans-serif; }
  main { max-width: 640px; margin: 0 auto; padding: 48px 20px 80px; }
  h1 { font-size: 30px; line-height: 1.2; margin: 0 0 4px; }
  h2 { font-size: 19px; margin: 32px 0 6px; }
  p, li { color: var(--ink); } .soft { color: var(--soft); } a { color: var(--accent); }
</style></head>
<body><main><p class="soft">Hey Sleepyhead</p><h1>${title}</h1>${body}</main></body></html>`,
  { headers: { "content-type": "text/html; charset=utf-8" } });

export const privacy = async () => page("Privacy", `
<p class="soft">Last updated 28 November 2026</p>
<p>Hey Sleepyhead lets someone you love record your alarm. It keeps only what that needs, and only until you unpair.</p>
<h2>What is stored</h2>
<ul>
  <li>The first name you type, your time zone and your wake window.</li>
  <li>The voice messages you record, and the reply clips you film.</li>
  <li>A notification token, so your phone can be told when a new alarm arrives.</li>
</ul>
<p>No email address, phone number, contacts or location. No account, no ads, no analytics, no tracking. Nothing is sold or shared with anyone.</p>
<h2>Who sees it</h2>
<p>Only the one person you paired with. Your voice messages and clips go to them and no one else.</p>
<h2>Where and for how long</h2>
<p>On servers run by Railway, our host. Everything stays until you unpair: <em>Unpair and delete everything</em>, at the bottom of the main screen, erases both of you, every voice and every clip at once. A clip you saved to your own photos stays in your photos.</p>
<h2>Children</h2>
<p>Hey Sleepyhead is not meant for children under 13.</p>
<h2>Contact</h2>
<p>Questions or a deletion request: ${contact()}.</p>`);

export const support = async () => page("Support", `
<p>Someone you love records your alarm and secretly picks the minute inside your wake window. When it rings, tap <em>Stop</em>, or <em>Reply</em> to film your first words back to them.</p>
<h2>Getting started</h2>
<p>One of you taps <em>Start a pair</em> and sends the 6-letter code. The other types a name, taps <em>I have a code</em> and enters it. Each of you sets your wake window, then records the other's alarm.</p>
<h2>What if they don't record anything?</h2>
<p>You're never left without an alarm: a backup rings at the end of your window, with the last voice they sent you.</p>
<h2>The alarm didn't ring</h2>
<p>Check that alarms are allowed for Hey Sleepyhead in Settings. Alarms ring even on silent and in Focus modes.</p>
<h2>Try it alone</h2>
<p>Enter the code <strong>DEMO42</strong>: you're paired with Sam, who has set your alarm to ring 2 minutes later.</p>
<h2>Delete everything</h2>
<p><em>Unpair and delete everything</em>, at the bottom of the main screen, erases both of you and everything you sent.</p>
<h2>Contact</h2>
<p>${contact()}. We usually answer within two days.</p>`);
