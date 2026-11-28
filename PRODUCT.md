# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
Anyone who wakes up better to a voice they care about than to a beep: couples (long-distance ones, across time zones,
are the founding case), friends, family, a parent waking a teenager. Two people pair; each is both the sleeper and the
one who wakes the other. The sleeper meets the app half-asleep, in the dark, at the alarm; the waker meets it at night,
recording for the other's morning.

## Product Purpose
Someone you love records your next alarm and secretly picks the minute it rings, inside the wake window you set. You
don't know what they'll say or when. It rings loud with their voice; you tap Stop, or Reply to film your first words
while their voice plays, and the clip goes back to them. Success: people get out of bed on the first ring, in a better
mood, and send the reply.

## Positioning
"You snooze a buzzer. You don't snooze them." The alarm is made by a person, not chosen from a list: their voice, their
minute, a surprise. The morning reply clip (their voice, your sleepy face) is the shareable moment.

## Operating Context
- Night: the waker records up to 30 seconds and picks a minute (or "Surprise me") in the other's window, often in another
  time zone; the app shows both times.
- Morning: a real system alarm (AlarmKit) on the lock screen, ringing through silent and Focus, with Stop and Reply.
- Reply: front camera films while their voice plays aloud; 20 seconds max; send, save, post.
- Pairing: a 6-letter code, no account, no email. DEMO42 pairs App Store reviewers with "Sam".
- A backup alarm rings at the end of the window with the last voice received, so a morning is never silent.

## Capabilities and Constraints
- SwiftUI, iOS 26+, iPhone only, portrait. AlarmKit draws the ringing screen itself (title, Stop, Reply, tint colour);
  the app controls only its own screens.
- One partner per person in 1.0. Several people waking you (first to record claims tomorrow) is planned after launch.
- Backend: a small Node server on Railway (`server/`); voices and clips in Postgres; unpair deletes everything.
- 1.0 is free, no in-app purchase; a paywall comes in an update. Push notifications arrive once the developer account
  is connected (it belongs to the founder's partner).
- Built solo for a 30-day hackathon judged on profit; first App Store submission planned 29 Nov 2026.

## Brand Commitments
- Name: Hey Sleepyhead. App Store: "Hey Sleepyhead: Partner Alarm", subtitle "Wake up to their voice".
- Line: "You snooze a buzzer. You don't snooze them."
- Voice (confirmed): playful, a bit teasing; mornings are a little game between two people (the 🤫 surprise).
- Reference the founder named for the look: cal.com's design, which he likes. Not yet a binding system.
- An app icon exists as a first draft (night-to-sunrise gradient, crescent moon, two sound waves), replaceable.

## Evidence on Hand
None yet: no users, ratings, testimonials or numbers. The founder tested the full loop on his own iPhone (28 Nov). Do not
invent reviews, counts or press.

## Product Principles
1. The person is the alarm: their voice and their choice of minute come first; the app stays out of the way.
2. Never a silent morning: reliability beats cleverness at 6 a.m.
3. Half-asleep proof: one obvious action per screen, big targets, readable in the dark.
4. The surprise is the fun: never reveal what or when before it rings.
5. Private by default: two people, no account, delete everything in one tap.
