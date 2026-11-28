---
version: 1
slug: "app-sleepyhead-screens-swift"
primary_target: "app/Sleepyhead/Screens.swift"
related_targets: []
---

## Scope and mode
All of Hey Sleepyhead's own screens (onboarding, pair code, home, record their alarm, reply camera, share card) plus the
app icon. Mode: Operate, native iOS. The ringing screen is drawn by iOS (AlarmKit): we set its title, tint and buttons.
Designed first on the claude.ai canvas (https://claude.ai/artifact/2LkRonX6yy3LN1nDeon5Mn), then built in SwiftUI.

## Audience, job, constraints
Two people, anyone (couples, friends, family). At night, half-awake in bed: record the other's alarm and pick the minute.
At 6 a.m., groggy: reply on camera. One obvious action per screen, 44pt targets, readable in the dark, Dynamic Type.

## Direction contract
THESIS: BeReal's own mechanic, a surprise moment and a front-camera reply, in its grammar of big type, real faces and
one obvious control, made light and soft by the inflated "hey!" icon. It refuses the sleep-app night sky and moon, the
grouped Settings list, and romantic pink.
OWN-WORLD (his calls, 28 Nov: light theme following the phone's dark mode; the ChatGPT "hey!" icon): white ground,
violet-tinted ink, lavender fills from the icon (#F5F0FD); one accent, the icon's deep violet #6A31E1, its blue #6184FB
only inside brand moments; one live red only for recording and ringing. Fredoka for display and the wordmark (rounded, like
the icon's letters), SF Pro for UI text. Violet pills with white labels; the record control is a glossy inflated violet
ball, the icon's material; every voice-and-face pairing is a dual frame; blur is the sealed state. Dark mode: near-black
violet ground, lighter violet accent.
STORY: at night you open it to wake them: one ball, one minute. Your own tomorrow sits sealed under blur. In the
morning you reply on camera, and the dual frame is the thing you post.
FIRST VIEWPORT (home): wordmark top left, settings top right; "Wake Maya up." huge, left-aligned in the top third, her
window in her time and yours beneath; your tomorrow as a blurred sealed card; the violet record ball, centred low, is the
primary action; her last reply as a dual-frame thumbnail at the bottom.
FORM: "Time to Wake Up", BeReal's grammar; rank 1 of the second-round grounded list (viral apps); seed key 26727ecf, re-roll 1, chosen as the pick card.
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Memorable moment
The sealed tomorrow: you can see something is waiting for you, blurred, and nothing else.

## Decisions after the critique (28 Nov, canvas version 19)
- Alarms declined is never silent: AllowAlarms states the cost; Home shows a dark "Alarms are off" card with Open Settings.
- Home has five states: nothing yet (backup promise), their alarm sealed (+ one-time camera ask), recorded tonight ("Done for tonight."), the morning after (replay + Reply on camera), alarms off.
- Record is two steps: speak (timer, waveform, stop only), then pick the minute with Send at thumb height.
- Reply is three steps: ready, filming, watch then Send or Retake. Its surround is warm white (#FFF6EC) in both themes: it lights the face. Share: "Sent to Maya.", Done first, Save and Post secondary.
- Joiner: name, code (six tiles, wrong-code message), wake time, record, ending, then their alarm permission. Camera is asked on Home when their first alarm lands.
- The glossy ball means record (and stop while recording), nothing else; play and sent are flat.
- Copy uses first names, never he/she, never a city (the app knows a time zone, not a town); cross-zone times carry a.m./p.m.
- The lock-screen title is the person: "<Name> says hey".
- Dark: ground #0E0B17, fills #1D1830, borders #2E2747, accent #8B6BFF with dark text on filled buttons, #B9A6FF for violet text.
- Every control is at least 44pt. No step dots.

## Unresolved
The dark versions of the remaining screens (derived from the three drawn). Whether the share card exports as video with a watermark in 1.0 or later.
