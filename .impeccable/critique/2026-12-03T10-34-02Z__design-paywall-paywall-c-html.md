---
target: Hey Sleepyhead paywall C (Couple Joy layout)
total_score: 19
max_score: 32
na_heuristics: 7,10
p0_count: 0
p1_count: 3
target_identity: "file:/Users/lenny.garnier/Self/hey-sleepyhead/design/paywall/paywall-c.html"
target_fingerprint: "sha256:f35dce1abeeadbef85040dae268deccff2897554005e743ab9a1f43bae5656f3"
target_path: /Users/lenny.garnier/Self/hey-sleepyhead/design/paywall/paywall-c.html
timestamp: 2026-12-03T10-34-02Z
slug: design-paywall-paywall-c-html
---
Method: dual-agent (A: design-review subagent · B: detector subagent)

## Design health: 19/32 (59%, Acceptable). Heuristics 7 and 10 n/a (Persuade surface).
1 Status 3 · 2 Real world 3 ("Continue" hides the purchase) · 3 Control 2 (Back 40pt, only exit) · 4 Consistency 2 (hand-drawn Back, list checks = selected check, people/person/partner) · 5 Error prevention 3 (six price figures) · 6 Recognition 3 (unselected card has no radio, 1.12:1 edge) · 8 Minimalist 2 ("both of you" x4, 60pt mid-screen void) · 9 Error recovery 1 (no loading/failed/restore states)

## Specificity
Close clone of Couple Joy (subtitle copied word for word). Brand line and teasing voice missing. Detector: 0 findings, browser overlay "No anti-patterns found". Measured: text contrast all >= 5.6:1; unselected card edge 1.12:1; Back/Terms/Privacy/Restore under 44pt; links in home-indicator zone, overlap the charge line by 4pt; 6 sizes, 4 weights.

## Priority issues
1. [P1] $0.99 buried: billed price 15pt = bullets, label louder. Fix: price 20 semibold ink, plan name 13, per-person 13 grey, charge line above the button.
2. [P1] Fixed 844pt layout: iPhone SE 667pt, content ~784. Fix: scroll top part, pin plans + CTA + links, banner min ~160.
3. [P1] Inverted rhythm: 60pt void list->plans, SAVE tag overhangs 11pt, 13pt from CTA, dead tap zone in SwiftUI. Fix: 24/12/24 on the 4-8 grid, tag inside the card's top-right.
4. [P2] Copy redundant and borrowed: bullet 1 not a feature, "both of you" x4, no "last step" framing. Fix: cut bullet 1, own-voice subtitle, one term, same punctuation.
5. [P2] 6 sizes / 4 weights, violet on 12 elements, filled checks = selected check. Fix: 4 sizes (28/20/15/13), 2 weights, checks violet on lavender, empty ring + 1pt border on unselected card.
6. [P2] Small targets: Back -> app's 44pt CircleIcon below the Dynamic Island; legal links 44pt rows above the home bar.
7. [P2] States for SwiftUI: StoreKit displayPrice per storefront, computed per-person and SAVE, hide tag if not real, loading/buying/failed/restore-none, force light.
Dares bullet stays P1 until dares ship with it.

## Personas
Jordan: "Continue" read as next setup step -> surprise Face ID sheet; Yearly not seen as tappable. Casey: Back far top-left and small; tag next to CTA invites mis-tap. Night setter: white screen + sunny room glare, 12-13pt fine print, accidental purchase risk.

## Minor
Hair touches the banner top; centred title differs from app's left titles; no wordmark; SAVE tag 11pt at the floor.

## Questions
Price as the headline? Where does the joiner see "you're covered"? Frame as the last step ("Your alarm is ready")?
