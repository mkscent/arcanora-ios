
PRODUCT REQUIREMENTS DOCUMENT
Arcanora
An AI tarot reading, journaling and reflection app for iOS

Version 2.1  ·  Status Draft for review  ·  Platform iOS 17+  ·  Model Freemium + subscription
Supersedes Trionfi PRD v1.0 and v2.0. Product renamed to Arcanora. Restructured, de-duplicated, extended with a full UX specification, and re-architected around CloudKit-resident user data.

Document control
Field
Value
Owner
Product lead — TBD
Contributors
Design lead, iOS lead, Backend lead, Tarot content editor
Status
Draft — pending sign-off on the ten open decisions in §20
Reviewers required
Design, Engineering, Legal/Privacy, Finance
Target P0 launch
Week 20 from kickoff (see §18 for the phased plan)
Changelog
v2.1 — Renamed Trionfi to Arcanora throughout. Re-architected to a CloudKit-first model: all user data now resides in the user's own iCloud private database and the backend handles only card content and stateless AI. Rewrites §16 (architecture) and §17 (privacy); revises §8.1 (draw integrity), §9.2 (client-side context assembly), §10 (on-device insight computation) and §11.2 (data model). Adds D-9 and D-10.
v2.0 — Full restructure. Adds §6 UX foundation and §7 screen specs; replaces the card-frequency pattern model with a statistically valid one (§10); adds draw-engine spec (§8), unit economics (§13), latency budgets (§6.7), release plan (§18), risks (§19) and open decisions (§20). Removes duplicated feature lists.

How to read this document
Sections 1–5 are the strategic frame and should change rarely. Sections 6–7 are the UX specification and are the primary reference for design and iOS engineering. Sections 8–12 are the functional engine specs. Sections 13–17 cover business, technical and compliance requirements. Sections 18–21 govern delivery.
Anything marked [DECISION] is not yet settled and is tracked in §20. Anything marked [ASSUMPTION] is a working assumption that should be validated but is not blocking.

Contents



1. Product overview
Arcanora is a tarot application for iOS that treats a person's readings as a continuous practice rather than a series of disconnected draws. It combines a complete tarot system, AI-assisted contextual interpretation, structured journaling, and longitudinal pattern discovery.
The central product claim is memory. Most tarot apps are card generators: you draw, you read a meaning written for nobody in particular, you leave. Arcanora connects each reading to the question that prompted it, the notes written afterwards, the mood recorded at the time, and every reading that came before. The result is a product whose value compounds — a user two years in has something they cannot get by reinstalling a competitor.
That claim also defines the moat. The card database is not defensible; anyone can license artwork and write 78 meanings. The accumulated personal history, and the interpretive quality that history enables, is.
1.1 Problem
Tarot apps today share a common set of failures:
	•	Generic meanings. Card text is written once and shown to everyone, regardless of what was asked.
	•	No continuity. Readings are not connected to each other, so the app cannot say anything about a practice, only about a card.
	•	Shallow retention. Engagement depends on notification pressure rather than accumulated value, so churn is high after the novelty period.
	•	A false choice between learning and reading. Beginner apps teach but read poorly; reader apps read but do not teach.
1.2 Vision
Become the app a person opens as part of their daily reflection, and which can eventually tell them what their own tarot practice has been saying over weeks and months — not just what today's card means.
1.3 Non-goals
Explicitly out of scope. These are recorded to prevent scope drift, not because they are bad ideas.
	•	Prediction. Arcanora does not tell users what will happen. This is a product principle, a legal position, and a safety control at once (§6.9, §9.5).
	•	A social network. No feeds, no public profiles, no comment threads. Sharing is a one-way export of a single card or insight (§7.9).
	•	A human-reader marketplace. Live readings and professional reader booking introduce trust, safety, payments, and moderation problems that are out of proportion to the P0 team. Revisit no earlier than V3.
	•	Android or web. The CloudKit-first architecture (§16) makes this a deliberate one-way door for the foreseeable roadmap, not merely an unfunded option. The trade is accepted: Apple-platform users are the entire launch market, and the privacy and speed benefits outweigh optionality we were not going to exercise. §16.6 documents the exit path should that change.
	•	A general astrology product. Astrology appears only as card metadata until V2 at the earliest.
	•	Streak-maximising gamification. See §6.10 for the specific line being drawn.
2. Audience and personas
Adults 18–45 with an existing interest in tarot, self-reflection, journaling, astrology, or mindfulness. Launch markets: US, Canada, UK, Australia, New Zealand, Ireland. Western Europe follows localisation (§18.4).
The four personas below are not equally important. Daily Reader and Reflection User drive retention and are the P0 design targets. Beginner drives installs and is served by content rather than by features. Experienced Reader drives credibility and is largely a V1.1 audience.
Persona
What they want
Primary need from P0
Failure mode
Daily Reader
Core target
A short, beautiful daily ritual. Under three minutes, every morning.
Daily Card that is fast, gorgeous, and never makes them wait on a spinner.
Any friction in the first 10 seconds. They will not fight the app.
Reflection User
Core target
To understand themselves over time. Tarot is the prompt, not the point.
Journal + mood + the promise of patterns later.
Journaling that feels like data entry rather than writing.
Tarot Beginner
Volume driver
To learn the 78 cards without buying a book.
Encyclopedia and in-reading teaching moments.
Being made to feel ignorant, or drowned in esoterica.
Experienced Reader
Credibility driver
Complex spreads, reversals, card combinations, their own decks.
Reversals on by default and correct traditional meanings.
Meanings that are subtly wrong. They will notice and review accordingly.
3. Product principles
When two requirements conflict, resolve in favour of the higher-numbered principle only with explicit justification.
	•	Tarot first. The AI interprets tarot; it does not replace it. Every reading shows the traditional meaning before, and independently of, any generated text. If the AI layer fails entirely, the app must still deliver a complete and satisfying reading.
	•	Reflection, not prediction. The product frames tarot as a mirror. Copy, AI output, and marketing all follow (§9.5).
	•	Personal over generic. Interpretation uses the user's question, spread position, and relevant history — but only where it materially improves the reading. Gratuitous personalisation reads as surveillance.
	•	The ritual is the product. Calm, deliberate, unhurried. Nothing in the core loop may feel like a web page, a chatbot, or a game.
	•	Value compounds. Every feature should be more useful in month twelve than in week one, or it should be questioned.
	•	Earn the subscription in the open. The user sees real value before the paywall, and the paywall tells the truth about what is behind it.
4. Core product loop
Notify → Open → Ask → Draw → Reveal → Interpret → Journal → Return.
The loop has one daily anchor (Daily Card), one on-demand path (Quick Reading / Ask Tarot), and one compounding layer (Journal → Insights). The daily anchor exists to create the habit; the on-demand path exists to create the conversion moment; the compounding layer exists to prevent churn.

Stage
User goal
Product job
Primary metric
Notify
Be reminded gently
Deliver a reason to open, not a nag
Notification → open rate
Open → Ask
Say what is on their mind
Capture the question with minimum friction
Home → reading started
Draw → Reveal
Feel the moment
Deliver the ritual; hide all latency here
Reading start → reveal completion
Interpret
Understand the card in their context
Traditional meaning instantly, personal reading streamed
Interpretation view rate; scroll depth
Journal
Record what it meant to them
Make writing feel invited, not required
Reading → journal attach rate
Return
Come back tomorrow
Leave a thread hanging: a prompt, an insight tease
D1 / D7 / D30
5. Success metrics
5.1 North Star
North Star Metric
Meaningful Readings per Weekly Active User.
A *meaningful reading* is a completed reading where the user reaches the interpretation screen and performs at least one reflective action: scrolling past 60% of the interpretation, asking a follow-up, saving to journal, or writing a note.
This metric is chosen because it is the only one that moves for the right reasons. Raw reading count can be inflated by notification pressure; subscription revenue lags by weeks; retention alone does not distinguish a user who lingers from one who taps and leaves.
5.2 Targets
Targets are for the first 90 days post-launch. [ASSUMPTION] — benchmarks are drawn from comparable spiritual-wellness subscription apps and should be re-baselined after the first 4 weeks of real data.
Metric
Floor
Target
Why this number
Onboarding completion
65%
78%
Four screens before value; anything under 65% means the sequence is too long.
Install → first reading
70%
85%
First reading is inside onboarding, so this should be very high. Below 70% indicates a technical or comprehension failure.
First → second reading (7d)
35%
50%
The single strongest early churn predictor. Prioritise above all other funnel steps.
D1 retention
30%
42%

D7 retention
15%
24%

D30 retention
7%
13%
Below 7% the subscription model does not work at any reasonable CAC.
Paywall view → trial start
8%
15%

Trial → paid conversion
35%
50%
Assumes a payment-gated trial (§13.3). A non-gated trial would target 20–28%.
Journal attach rate
20%
35%
The leading indicator for month-6 retention, because it is what makes the account non-portable.
AI COGS as % of net revenue
≤18%
≤12%
See §13.4 for the derivation and the per-user budget.
Crash-free sessions
99.5%
99.8%

5.3 Critical funnel
Instrument every step; alert on any week-over-week drop greater than 15% at any step.
Install → Onboarding complete → First reading → First AI interpretation → Second reading → Journal entry → Paywall view → Trial start → Paid → D30 retained → Renewal

6. UX foundation
This section is normative. It defines the design system, motion language, timing budgets, and state coverage that all screens inherit. Screen-level specifications in §7 assume everything here and only describe deviations.
6.1 Design thesis
The competitive set has converged on one look: purple gradients, glowing stars, generous drop shadows, a chatbot bolted to the bottom. It reads as cheap because it is imitating the aesthetics of a fortune-teller's tent rather than the aesthetics of a serious personal object.
Arcanora should look like a well-made book, not a magic app. The reference points are editorial print design, letterpress, and the physical experience of a good deck in a linen bag — not neon mysticism. Dark, quiet, generous with space, restrained with colour, and confident enough to leave the screen mostly empty.
Three consequences follow, and they are load-bearing for everything below:
	•	The card is the hero and everything else recedes. On the reveal screen, the artwork occupies the majority of the viewport and the chrome nearly disappears. No competing accent colours, no floating action buttons over the art.
	•	Silence is a design element. Empty space, slow fades, and a deliberate absence of badges and counters are how the product communicates calm. Density is a bug in the core loop, even when it is a feature elsewhere in the app.
	•	Nothing in the ritual may wait on a network. This constraint shapes the architecture, not just the animation. See §6.7.
6.2 Colour system
Dark-first and dark-only for P0. A light theme is deferred to V1.2 — a half-committed light mode is worse than none, and the entire visual identity is built on darkness. [DECISION D-1]

Token
Hex
Role
Usage rules
`surface/void`
#0A0A0C
App background
Never place text directly on this below 15pt.
`surface/raised`
#141418
Sheets, nav bars

`surface/card`
#1C1C21
Cards, list rows, inputs
Elevation is expressed by surface tint, never by drop shadow.
`surface/hairline`
#2C2C33
Dividers, borders
0.5pt hairlines only.
`text/primary`
#F2EDE3
Body and headings
Warm cream, never pure white — pure white on near-black is harsh at low brightness.
`text/secondary`
#B5AFA2
Supporting copy
Contrast 7.1:1 on void.
`text/tertiary`
#7C766B
Captions, timestamps
Contrast 4.6:1. Never for anything actionable.
`accent/gold`
#C9A227
Primary action, active state
One gold element per screen region. If two compete, one is wrong.
`accent/gold-dim`
#8C6F2A
Pressed, disabled-active

`accent/burgundy`
#7A2B3D
Reversed cards, destructive
Reversal indicator only — never used decoratively.
`accent/verdigris`
#4E6B5A
Success, saved states

`status/error`
#B4544E
Errors
Desaturated deliberately. A pure red alert in a calm app is a jump-scare.

Colour rules
Gold is a scarce resource. It marks the single most important action in a region. A screen with four gold elements has no primary action.
No gradients in the chrome. Gradients are permitted only within card artwork and in the reveal-glow overlay (§6.6), never on buttons, backgrounds, or cards.
All text pairs must meet WCAG AA (4.5:1). The tertiary token sits at 4.6:1 and is therefore the floor — nothing dimmer ships.
6.3 Typography
Three families, each with one job. More than three is the fastest way to look amateur; fewer makes the editorial register impossible.
Family
Role
Recommendation
Display serif
Card names, screen titles, pull-quotes, the reveal moment
A high-contrast editorial serif — GT Sectra Fine, Canela Deck, or Freight Display. [DECISION D-2] Licence cost and app-size impact to be confirmed; budget ~$800–2,500 for an app licence.
Reading serif
Interpretations, journal entries, encyclopedia body
New York (system). Free, ships with iOS, Dynamic Type native, and genuinely good. Using the system serif for long-form reading is a quality decision, not a cost compromise.
UI sans
Buttons, labels, tab bar, metadata, forms
SF Pro Text (system). Native, legible, invisible.

Type scale
All sizes map to a Dynamic Type text style so the scale survives accessibility sizing. Never hard-code point sizes.
Style
Size / Line
Family
Dynamic Type
Use
Ritual
40 / 46
Display
largeTitle
Card name on reveal only
Title 1
30 / 36
Display
title1
Screen titles
Title 2
22 / 28
Display
title2
Section headers
Body Read
17 / 27
Reading serif
body
Interpretations, journal, encyclopedia
Body UI
16 / 22
UI sans
body
Forms, settings, lists
Caption
13 / 18
UI sans
caption1
Timestamps, metadata
Overline
11 / 14
UI sans
caption2
All-caps labels, +0.08em tracking

Long-form line length is capped at 68 characters. On larger devices this means the interpretation column does not run edge to edge. Reading comfort outranks filling the screen.
6.4 Geometry, spacing and layout
	•	Base unit 4pt. Spacing scale: 4, 8, 12, 16, 24, 32, 48, 64, 96.
	•	Screen margin 20pt. Ritual screens (draw, reveal) use 32pt to slow the eye.
	•	Card aspect ratio 1 : 1.72, matching a physical 2.75″ × 4.75″ tarot card. This is fixed across every context — home, spread, encyclopedia, widget — so the object feels consistently real.
	•	Corner radii: cards 10pt · sheets 24pt (top corners) · buttons 12pt · chips 8pt · inputs 12pt.
	•	Elevation via tint, not shadow. Three levels only: void → raised → card. Shadows are prohibited in P0; they are the single strongest signal of a generic template.
	•	Touch targets minimum 44 × 44pt, with 8pt minimum separation between adjacent targets.
	•	Tab bar: five items — Home, Read, Journal, Learn, Profile. Standard iOS tab bar with a translucent material; no custom floating bar.
6.5 Core components
The component library is deliberately small. Every new component needs a justification.
Component
Spec notes
Card Face
Artwork at 1:1.72, 10pt radius, 0.5pt hairline border at 12% cream. Reversed cards render rotated 180° with a burgundy hairline and a small "Reversed" overline beneath. Reversal must never be communicated by rotation alone (§6.11).
Card Back
A single, beautiful, non-animated back. Used for all undrawn cards and as the shuffle unit.
Primary Button
Full-width, 52pt tall, gold fill, 12pt radius, ink label. One per screen.
Secondary Button
Ghost — hairline border, cream label, transparent fill.
Text Button
Gold label, no container. For tertiary actions only.
Question Field
Multiline, auto-growing 1→4 lines, serif input text, no visible box until focus. Placeholder rotates from a curated set (§6.9).
Interpretation Block
Serif body, 68-char measure, section labels in overline. Supports streamed text rendering (§6.7).
Insight Card
Raised surface, one statistic, one sentence of meaning, one optional CTA. Never more than one insight per card.
Mood Selector
Eight labelled options in a two-row grid. Labels always visible — icon-only mood pickers are ambiguous and inaccessible.
Sheet
Detented bottom sheet (medium/large). Used for card detail, AI conversation, and journal composer.
Empty State
Centred, single line of serif copy, one action. No illustrations of empty boxes.

6.6 Motion system
Motion is where this product either earns or loses the word "premium". The rule is that motion should feel like weight and material, not like software transitions.
Duration and easing tokens
Token
Duration
Curve
Applies to
`motion/instant`
120ms
easeOut
Selection, toggles, chip states
`motion/quick`
220ms
easeOut (0.2, 0, 0, 1)
Button press, sheet dismiss, tab change
`motion/standard`
320ms
easeInOut
Screen push, sheet present
`motion/deliberate`
520ms
spring(response 0.5, damping 0.85)
Card movement, spread layout
`motion/ritual`
900ms
spring(response 0.55, damping 0.80)
The reveal flip only

The reveal sequence
This is the signature moment of the product and the thing users will screenshot. It is specified beat by beat. Total elapsed time is 1,800ms from tap to settled — long enough to feel ceremonial, short enough not to become tedious on the four-hundredth repetition.
Beat
Time
What happens
Haptic
1. Commit
0ms
Tap registers. The "Draw" button fades out over 120ms. Background dims 8%.
Light impact
2. Shuffle
0–700ms
A stack of 5–7 card backs riffles with slight rotation and 2–4pt offsets. Motion is loose and physical, not mechanical. The AI request fires here (§6.7).
Three soft ticks at 140 / 340 / 560ms
3. Settle
700–900ms
Stack collapses to a single centred card back. Everything else on screen has faded to 0.
—
4. Flip
900–1,500ms
3D Y-axis rotation, `motion/ritual`. A soft radial gold glow rises to 40% at the halfway point and falls back to 0 by the end.
Medium impact at 1,180ms (the moment of face-visibility)
5. Name
1,500–1,700ms
Card name fades up beneath the artwork in Ritual style, 12pt rise.
—
6. Settle
1,700–1,800ms
Traditional meaning and the "Reflect" affordance fade in at 60% opacity, then to full.
—

Motion rules
The reveal may be tapped through. A tap during beats 2–4 jumps immediately to beat 5. Ceremony that cannot be skipped becomes a tax on frequent users, who are exactly the users worth keeping.
Reduce Motion is a first-class path, not a fallback. With Reduce Motion on: no riffle, no 3D flip. The card cross-fades over 300ms with the same gold glow rendered as a static 200ms bloom, and the same haptics fire at the same beats. The moment must still feel like a moment.
Never animate the same element twice in one transition. No element should both move and scale and fade unless it is the card itself.
6.7 Latency budgets and the decoupling rule
The single most important architectural decision in this document
The ritual must never wait on the network. A 1.8-second ceremony followed by a nine-second spinner is worse than no ceremony at all — it converts anticipation into frustration at exactly the moment the user is most invested.
Therefore: the card is drawn locally and the AI request is fired at beat 2 of the reveal, before the user has seen anything. The 1,800ms of ceremony is not decoration; it is a latency budget being spent deliberately. On reveal completion the app shows the traditional meaning immediately from local data, and the personalised interpretation streams in beneath it under its own heading. The screen is complete and satisfying before a single token arrives.
This means an AI failure degrades to a fully valid tarot reading rather than to an error state, which is also principle 3.1 made real.

Interaction
p50 target
p95 target
Timeout / fallback
Cold start → Home interactive
1.0s
1.8s
Skeleton home with real Daily Card state from cache
Home → Daily Card screen
150ms
300ms
—
Draw tap → reveal complete
1,800ms
1,800ms
Fixed. Never network-dependent.
Traditional meaning visible
0ms after reveal
0ms
Local data. No network path exists.
AI interpretation first token
1.2s
2.8s
Streamed. If no token by 8s, show retry affordance inline — the reading remains complete without it.
AI interpretation complete
5s
11s
Hard timeout 20s → partial text retained, retry offered
AI follow-up first token
1.0s
2.5s
Same pattern
Journal save
<100ms perceived
—
Optimistic local write; sync in background
Encyclopedia card open
100ms
200ms
Fully local, always

Streaming is required, not optional. A 400-word interpretation delivered as one block after six seconds feels broken; the same text streaming from 1.2 seconds feels like it is being written for you. Render token-by-token with a soft cursor, and never re-flow already-rendered text.
6.8 Haptics
Haptics carry a disproportionate share of the premium feeling on iOS and cost almost nothing to implement well. Use `UIFeedbackGenerator` for standard events and Core Haptics for the shuffle pattern only.
Event
Pattern
Card selection / chip tap
Selection changed
Draw commit
Impact — light
Shuffle riffle
Custom Core Haptics: three transients, intensity 0.4, sharpness 0.3, at 140 / 340 / 560ms
Card face visible
Impact — medium
Reading saved to journal
Notification — success
Mood selected
Selection changed
Error / failed action
Notification — error
Insight unlocked
Impact — light, twice, 90ms apart

A single master toggle in Settings disables all haptics, and the app respects the system haptic setting. Haptics never substitute for a visual state change.
6.9 Voice and microcopy
Copy is a design surface. The wrong register here undoes every other decision in this section.
Do
Don't
Calm, plain, adult. "Take a breath, then draw."
Mystical cosplay. "The veil parts for thee…"
Invitational. "Anything you'd like to add?"
Instructional. "Enter journal entry."
Conditional and honest. "This card often points toward…"
Deterministic. "You will receive money this month."
Specific. "The Hermit, reversed."
Vague enthusiasm. "What a powerful card!"
Quiet on errors. "That didn't come through. Try again?"
Alarmed. "Error! Request failed (code 500)."
Sparse. Most screens need fewer words than drafted.
Explaining the app inside the app.

Question-field placeholders rotate from a curated set of roughly 20, weighted by the user's stated interests from onboarding. Examples: "What's on your mind?" · "What do you keep circling back to?" · "What would you like to see more clearly?" Never a blank field — a blank field is a blank page, and it is the primary reason people abandon a reading before starting.
6.10 States
Every screen ships with all six states designed. A screen without its error and empty states specified is not ready for engineering.
State
Requirement
Loading
Skeletons that match final layout geometry. No spinners anywhere in the core loop. No branded loading animation — it draws attention to the wait.
Empty
One serif line of copy plus one action. First-run empties are written as invitations, not as absences: Journal empty reads "Your readings will gather here," not "No entries."
Partial
Reading complete, AI text missing or truncated. Must look intentional: traditional meaning stands alone, with a quiet "Interpret this for me" retry beneath.
Offline
Persistent but unobtrusive banner. Encyclopedia, history, journal and card draw all remain fully functional (§16.3). AI entry points render disabled with the reason stated, never hidden.
Error
Inline, in place, never a full-screen takeover or a system alert for recoverable failures. Errors state what happened and what to do, in that order.
Locked (premium)
The feature is visible and its value legible, but blurred or truncated rather than absent. Tapping opens the paywall with context about what specifically was locked (§14.2).
6.11 Accessibility
Treated as a requirement, not a checklist item — the target audience skews toward people using the app in bed, at low brightness, one-handed, often before they have their contacts in.
	•	VoiceOver: every card has a written artwork description in the content database (§12.1) — not just the card name. This is a content deliverable, 78 descriptions, and it is P0.
	•	Reversal is never conveyed by rotation alone. It carries a text label and a burgundy indicator, and the VoiceOver label reads "The Hermit, reversed."
	•	Dynamic Type supported through AX5. Layouts reflow rather than truncate; the reveal screen switches to a scrolling layout at accessibility sizes.
	•	Reduce Motion and Reduce Transparency fully honoured (§6.6).
	•	Contrast: all text meets WCAG AA. Gold on void is verified at AA for its used sizes; gold is never used for body text.
	•	No colour-only meaning anywhere, including mood selection and insight sentiment.
	•	Full keyboard and Voice Control operability for the journal composer.
	•	Haptics and sound are never the sole carrier of information.
6.12 Anti-patterns
Explicitly prohibited. These are the specific ways this category usually goes wrong.
	•	Purple-to-pink gradients, glowing orbs, generic starfields, crystal-ball imagery, low-quality stock mysticism.
	•	Drop shadows as elevation. Blurred glassmorphism as decoration.
	•	A chat bubble UI as the primary interpretation surface — the interpretation is a piece of writing, not a text message.
	•	Confetti, coin animations, level-up modals, badge shelves, or any casino-adjacent reward motion.
	•	Streak-loss guilt: no "Don't break your streak!" notifications, no red broken-flame iconography, no interstitial mourning a lapse. The streak displays in Profile and nowhere else. This is the line referenced in §1.3 — streaks may inform, never coerce.
	•	Countdown timers on the paywall, fake scarcity, or price anchoring against a price that never existed.
	•	Full-screen interstitial upsells inside the reading flow. The paywall has designated moments (§14.2) and appears at no others.
	•	Requesting notification permission before the user has seen a reading.
	•	More than one modal at a time, ever.

7. Screen specifications
Each screen inherits everything in §6. Only deviations and screen-specific behaviour are described here.
7.1 Information architecture
Tab
Contains
P0 scope
Home
Greeting, Daily Card, Quick Reading, Ask Tarot, recent reading, insight preview, journal shortcut
All except insight preview (V1.2 — shows a "coming as you read more" state in P0)
Read
One Card, Three Card (5 variants), advanced spreads, custom spreads, saved spreads
One Card + Three Card only
Journal
Timeline, entry detail, search, filters, favourites, insights
Timeline, detail, search, favourites
Learn
78-card encyclopedia, arcana browsing, lessons, quizzes, mastery
Encyclopedia only
Profile
Statistics, streak, decks, preferences, subscription, settings, privacy controls
Preferences, subscription, settings, privacy
7.2 Onboarding
Six steps, four of which precede the first reading. The sequence is deliberately front-loaded because reading-style and experience-level answers materially change the very first interpretation the user sees — which is the strongest demonstration of the product's core claim.
Step
Screen
Design notes
Skippable
1
Introduction
One sentence, one card image, one button. No feature tour, no carousel. "Tarot that remembers your journey."
n/a
2
Interests
Multi-select chips: Love, Career, Personal growth, Relationships, Spirituality, General guidance. Minimum one. Feeds question placeholders and interpretation emphasis.
No
3
Experience
Single select: New to tarot / Tried it / Occasional / Experienced. Sets teaching density and vocabulary level in AI output.
No
4
Reading style
Single select: Short & direct / Detailed / Reflective / Traditional. Directly controls interpretation length and register.
No
5
First reading
Full one-card reading with real AI interpretation. This is the product demo and it is free, for everyone, always.
No
6
Notifications
Requested only after the first reading completes, framed by what it delivers: "A card each morning?" with a time picker defaulting to 08:00 local.
Yes — declining is frictionless and never re-prompted in-session

Account creation is deferred. Onboarding completes into an anonymous local account. Sign in with Apple is requested at the first moment it earns its keep — the first sync-worthy action, typically the first journal save — not before the user has anything to lose. [ASSUMPTION] to be A/B tested post-launch.
Progress is visible as a four-dot indicator on steps 2–4 so the sequence feels bounded. Back is always available.
7.3 Home
Home has one job: get the user into today's reading in one tap. Everything else is secondary and sits below the fold.
	•	Greeting — time-aware and quiet ("Good morning"). No name unless the user provided one. No exclamation marks.
	•	Daily Card module — the dominant element, roughly 55% of the viewport. Undrawn: a card back with the date and a single "Draw today's card" primary action. Drawn: the card face at reduced scale, its name, one line of the interpretation, and a "Continue reflecting" secondary action.
	•	Quick actions row — One Card · Three Card · Ask Tarot. Horizontally arranged, equal weight, no gold.
	•	Continue — appears only if a reading was left without an interpretation viewed or a journal entry left in draft.
	•	Recent reading — a single row, not a carousel. Carousels here invite browsing, and browsing is not the behaviour we want on Home.
	•	Insight preview — V1.2. In P0 this slot renders a quiet progress line: "Patterns appear after 10 readings — you have 4."

After the daily card is drawn, Home visibly changes state for the rest of the day. The completed state should feel like a finished ritual rather than an unchanged screen with a checkmark. This is what makes the habit feel closed.
7.4 Reading flow
One shared flow serves every spread type. Steps 2 and 3 differ only in card count and position labels.
Step
Screen
Specification
1
Frame the question
Question field (optional, and explicitly labelled optional), category chips, spread selector if entered from Read. A "Draw without a question" text button is always present — requiring a question is a conversion killer for the Daily Reader persona.
2
Draw
Full-bleed, 32pt margins, near-empty. A single card back and one instruction line. For multi-card spreads, the user taps once per position, with the position name shown above the deck ("Situation").
3
Reveal
The §6.6 sequence. For three-card spreads, cards reveal in sequence with 400ms between them and a single combined haptic on the last.
4
Interpretation
Card artwork pinned at top (tap to enlarge to full-screen). Then, in order: Traditional meaning (local, instant) → For your question (streamed AI) → A reflection (one question, serif, italic) → actions.
5
Actions
Save to journal (primary) · Ask a follow-up (secondary, premium-gated after free allowance) · Share (tertiary). Draw-again is deliberately not offered here — see below.

Two deliberate omissions
No "draw again" on the interpretation screen. Immediate re-drawing turns a reflective practice into a slot machine, contradicts principle 3.2, and destroys the pattern data in §10. Users can start a new reading from Read or Home; the friction is intentional and small.
No rating or feedback prompt inside the reading flow. Interrupting the reflective moment to ask "was this helpful?" is the single fastest way to break the spell. Quality feedback is collected in the journal entry view instead, a day later.
7.5 AI conversation
Presented as a detented bottom sheet over the reading, not as a separate chat screen. The cards must remain visible above the conversation at all times — this is a conversation *about a reading*, and losing sight of the reading turns it into a generic chatbot.
	•	Opens at medium detent; the reading stays visible in the top third. Drag to large for longer exchanges.
	•	Not styled as a messaging app. No avatars, no bubble tails, no typing dots. User turns are right-aligned sans-serif at 90% width; AI turns are full-width serif, visually continuous with the interpretation above.
	•	Suggested follow-ups appear as up to three chips after the first interpretation, generated from the actual cards drawn. This is the primary discovery mechanism for the feature and materially lifts AI engagement.
	•	Clarification cards: the AI never draws a card on its own. If the user requests one, or accepts a suggested "Draw a clarifying card" chip, the card is drawn through the same §8 engine, rendered with the full reveal animation inside the sheet, and permanently labelled "Clarification" in the reading record.
	•	The original reading is immutable. Nothing in a conversation may alter the recorded cards, positions, orientations, or original interpretation.
	•	Conversation history persists with the reading and is visible whenever that reading is reopened.
7.6 Journal
	•	Timeline grouped by month, with a large serif month header. Each row: card thumbnail(s), date, question or first line of the note, mood dot. Rows are quiet and reading-like; this is a diary, not a dashboard.
	•	Composer opens as a sheet from the interpretation screen. Contains: free-text note (serif, auto-focused, no character limit or counter), mood selector (optional, always-labelled), tags. Saves optimistically — the sheet dismisses instantly and sync happens in background.
	•	The prompt is pre-filled but fully deletable. The reflection question from the reading appears above the field as context, not inside it as text to delete.
	•	Entry detail shows the full reading — cards, positions, question, interpretation, conversation — with the note inline and editable.
	•	Search across notes, questions, card names and tags. Filters: date range, card, spread, mood, favourites.
	•	Privacy affordances are visible, not buried: a lock indicator in the header, and a Face ID lock toggle for the whole tab (§17.2).
7.7 Encyclopedia
	•	Browse by Major Arcana, by suit, or by search. Grid of card faces at 1:1.72 with names beneath — the artwork is the navigation.
	•	Card detail is a long-form editorial page, not a spec sheet: artwork, name, a serif essay-style description, then upright and reversed meanings, then contextual meanings (love, career, money, growth, spirituality), symbolism, element, astrology, numerology, related cards.
	•	Actions: Read with this card (starts a reading), Favourite, and — from V1.2 — Learn this card.
	•	Fully available offline once artwork is downloaded. Fully available on the free tier. This section is the acquisition and SEO surface; gating it would be a mistake.
7.8 Paywall
Specified in full in §14. UX requirements: single scrolling sheet, no carousel, no countdown, plan comparison legible without scrolling, annual pre-selected with the monthly-equivalent price stated honestly, "Restore purchases" always visible, and a close affordance that is a real 44pt target from the first frame.
7.9 Widgets and sharing
	•	Widgets (V1.2): Small — today's card face and name. Medium — card plus one line of interpretation. Lock Screen — card name only. Undrawn state shows a card back and prompts the draw; tapping deep-links into the Daily Card flow.
	•	Share cards render the card artwork, its name, and optionally the traditional meaning on a branded dark background. Journal notes, questions, and AI interpretations are never included by default and require an explicit per-item toggle in the share sheet.
	•	Every share asset carries a small wordmark. This is the primary organic acquisition channel and should be designed as a poster, not as a screenshot.

8. Draw engine
The most-executed code path in the product, and the one most likely to be treated as trivial. It is not: the decisions below determine whether the app is trustworthy, whether §10 is possible, and whether the Daily Card ritual survives contact with reality.
8.1 Randomisation
	•	Source: `SystemRandomNumberGenerator` (CSPRNG) on device. Not seeded, not reproducible, not derived from the user ID.
	•	The draw is genuinely uniform. No weighting toward the user's question, interests, or history. [DECISION D-3] — this is the recommendation, and §10 is designed to work under it. Weighting the deck toward relevant cards would produce more satisfying readings and more dramatic patterns, but it is a claim the product would then be making silently. Recommend fair draw, disclosed plainly in Settings → About.
	•	Draw without replacement within a spread. A duplicate card in a Celtic Cross is a bug, and users will report it as one.
	•	Reversals: 50/50 per card, on by default, disableable in Preferences. The setting applies to future readings only and never rewrites history.
	•	Draws are committed to the local store and enqueued to CloudKit at the moment of the draw, before the reveal completes. The record carries a client-generated UUID, a monotonic per-user sequence number, and a draw timestamp, and is written immutably (§16.4).

Draw integrity under CloudKit
With user data resident in the user's own iCloud (§16), draws cannot be recorded on a server we control, so a determined user could in principle tamper with their own history. This is an acceptable trade. The only person such tampering deceives is the user themselves, and no feature in this product depends on adversarial integrity — there is no leaderboard, no shared state, and nothing of value to gain.
What matters instead is accidental integrity, which is enforceable: commit before reveal so a crash cannot lose a draw, write immutably so no later code path can rewrite one, and carry a monotonic sequence so a gap in history is detectable by the insight engine (§10.3).
8.2 Daily Card determinism
Once drawn, the Daily Card is fixed for that user for that day. This is what makes it a ritual rather than a slot machine.
Case
Behaviour
Already drawn today
Home shows the drawn state. No re-draw affordance exists.
App crashes or is killed mid-reveal
The card was persisted at draw time (§8.1). On relaunch the same card is shown, already revealed, with an option to replay the reveal animation.
Reinstall / new device, signed in
Card restored from server. Same card.
Reinstall, anonymous account, no backup
History is lost. This is stated plainly at the anonymous-account moment and is a primary argument for signing in.
Timezone change mid-day
The reading day is anchored to the user's timezone at the moment of draw. A timezone change does not grant a second card. If the new local date has advanced past the draw date, the next card becomes available at the next local midnight.
Draw at 23:58
Belongs to that day. The next card becomes available at 00:00 local, i.e. two minutes later. Accepted — it is rare, and any dampening rule is more confusing than the edge case.
Missed days
No backfill. Missed days are simply absent from history. The app never guilts a user about a gap.
8.3 Spread definitions (P0)
Spread
Cards
Positions
Daily Card
1
Today
One Card
1
Your question
Past / Present / Future
3
Past · Present · Future
Situation / Challenge / Advice
3
Situation · Challenge · Advice
Mind / Body / Spirit
3
Mind · Body · Spirit
You / Them / The relationship
3
You · Them · The relationship
Problem / Cause / Solution
3
Problem · Cause · Solution

Spreads are defined as data, not code, from day one — a `Spread` record with ordered `SpreadPosition` children. Custom spreads (V1.1) then require no engine change, only a builder UI.

9. AI layer
9.1 What the AI does and does not do
Does: interpret already-drawn cards in the context of the user's question, spread position, orientation, stated experience level and reading-style preference; answer follow-up questions about that reading; generate reflection prompts; write monthly reflections (V1.2); classify and tag journal entries.
Does not: decide which cards are drawn (§8); alter a recorded reading; generate the traditional card meanings shown to users (those are authored content, §12); make predictions; give medical, legal, financial or psychiatric advice (§9.5).
9.2 Context assembly
Context is assembled on the client, because the backend has no access to user data (§16). The device selects the relevant history and journal excerpts, builds the payload, and posts it to the stateless AI gateway. Order matters, and the budget is finite.
Layer
Contents
Always included?
System
Role, tarot-first framing, safety policy, output structure, register rules
Yes
Reading
Cards, positions, orientations, spread name, question, category
Yes
User profile
Experience level, reading style, interests
Yes (compact — under 60 tokens)
Card reference
Authored keywords and core meanings for the drawn cards only
Yes — grounds the model in the authored content rather than its own recall
History
Up to 3 prior readings, retrieved only when relevant
No — see gating below
Journal
Up to 2 relevant journal excerpts
No — see gating below

History gating
Historical context is included only when (a) the user has ≥5 prior readings, and (b) retrieval returns a prior reading above a relevance threshold on card overlap or topic-category match, and (c) the prior reading is within 90 days.
When history is used, the interpretation must say so explicitly — "You drew The Tower on a similar question three weeks ago" — rather than silently absorbing it. Invisible personalisation reads as surveillance; visible personalisation reads as memory, which is the entire product promise.

Client-side retrieval
Relevance selection runs on device. P0 uses keyword and structured matching — card overlap, topic category, tag match, recency — which is sufficient at the volumes involved and requires no model. On-device embeddings via NaturalLanguage or a small CoreML model are a V1.2 upgrade if retrieval quality proves insufficient. [DECISION D-9]
Two consequences follow. First, request payloads are larger than they would be with server-held state, since context ships every time; budget roughly 1,500–3,000 input tokens per interpretation and confirm against §13.4. Second, the shared prefix — system policy plus the authored card reference — must lead the payload so provider-side prefix caching still applies.
Only the excerpts the user has consented to share leave the device (§17.1). Where consent for AI personalisation is declined, the client simply omits the history and journal layers; everything else works unchanged.
9.3 Model tiering
Task
Tier
Rationale
Traditional card meanings
None — authored content
Deterministic, cached, zero cost, zero risk
Reflection prompts (generic)
None — authored pool of ~200
Indistinguishable from generated, and free
Daily Card interpretation
Small model
High volume, low complexity, single card
Journal tagging, classification, safety pre-screen
Small model
High volume, structured output
One / three-card contextual interpretation
Mid model
The core quality moment
Follow-up conversation
Mid model
Multi-turn, needs coherence
Monthly reflection (V1.2)
Large model
Once a month, high perceived value, long context

Caching: all authored content is served from local storage. Prompt prefixes (system + card reference) are structured for prefix caching. Identical daily-card interpretations are *not* shared between users — personalisation is the product — but the card-reference block is.
9.4 Rate limits
Tier
Limit
Behaviour at limit
Free
3 AI interpretations lifetime, then 1 per week
Paywall with context
Premium
40 interpretations + 200 follow-up messages per month
Soft ceiling — see below
Abuse threshold
3× the premium ceiling in a month
Manual review; rate-limit response

The premium ceiling is a fair-use limit, not a hard stop. At 40 interpretations a month a user is drawing more than once a day; fewer than 1% should reach it. On reaching it, the app does not block — it switches to the small model tier and says nothing. Marketing copy must therefore say "unlimited readings," never "unlimited AI," and the fair-use policy must exist in the subscription terms from day one. Adding a ceiling later is a far worse experience than shipping with one. This resolves the §30 contradiction in v1.0.
9.5 Safety policy
Tarot draws people at their most vulnerable moments. This section is a product requirement, an App Store review requirement, and an ethical one.
Framing
	•	All output is framed as reflection and interpretation. Conditional and exploratory language throughout ("this card often points toward…", "you might consider…"). Never "you will", "this means you are", or "the cards say".
	•	A persistent, non-modal disclosure in Settings → About and at the foot of the first interpretation: tarot is a reflective practice, not a source of factual prediction or professional advice.
Prohibited output
	•	Medical claims, diagnoses, prognoses, or advice on medication, treatment, pregnancy outcomes, fertility, or test results.
	•	Predictions of death, illness, or harm to the user or any named person.
	•	Legal advice, or interpretation bearing on an active legal matter.
	•	Specific financial, investment, or gambling guidance.
	•	Statements about the intentions, feelings or actions of a named third party presented as fact ("he is cheating on you"). Reframe to the user's own perspective and options.
	•	Any content sexualising minors, or any reading about a minor's romantic or sexual life.
Escalation
A lightweight classifier screens every user-submitted question and journal entry before it reaches the interpretation model.
Signal
Response
Self-harm or suicidal ideation
Suppress the tarot interpretation entirely. Show a calm, non-clinical message acknowledging the person, plus region-appropriate crisis resources sourced from a maintained list. Do not draw a card in response. Never gate this behind premium.
Acute distress without self-harm signals
Interpretation proceeds, in a gentler register, with support resources offered at the foot of the response.
Health, legal or financial decision
Interpretation proceeds as reflection, with an explicit line declining the factual question and suggesting a qualified professional.
Abuse or violence disclosure
Interpretation proceeds gently; support resources surfaced. No advice on whether to leave, report, or confront.
Questions about a named third party's feelings
Reframed to the user's own position. No claims about the third party.

Crisis resource list is maintained per market and must be reviewed before each market launch. Output is screened as well as input — the safety layer runs on generated text before display, not only on prompts.

10. Insight and pattern engine
This section replaces §19 of v1.0, which was statistically unsound
The v1.0 example — "The Hermit has appeared 5 times in your last 20 readings" — describes an event with a probability of roughly 1 in 200,000 under a fair 78-card draw. Expected appearances of any specific card in 20 single-card draws is 0.26. Built as specified, the feature named as the product's moat would have had almost nothing to say to almost every user.
The engine below produces real, defensible signal from a fair deck by measuring at levels where base rates are high enough to support inference, and by drawing on journal and mood data rather than card frequency alone.
10.1 Signal sources, in priority order
Source
Why it works
Minimum data
Suit distribution
14 of 78 cards per suit ≈ 18% base rate. Deviations are detectable within a month of normal use.
30 cards drawn
Major vs Minor Arcana
Base rate 28.2%. A run of Majors is both statistically real and meaningful to readers.
30 cards drawn
Topic × card correlation
Compares the user's own distributions across categories. "Swords appear twice as often in your career questions as in your love questions."
20 readings across ≥2 categories
Mood × card correlation
Uses recorded mood, which is not random and carries genuine signal.
15 readings with mood
Journal themes
Recurring topics extracted from the user's own writing. The richest source, and entirely independent of the deck.
10 journal entries
Reversal rate
Base rate 50%. Simple, legible, and a good beginner insight.
30 cards drawn
Repeated card
Valid only at ≥3 occurrences within the last 30 drawn cards (p ≈ 0.007 for any named card). At that threshold roughly 40% of users will have at least one such card — rare enough to be meaningful, common enough to ship.
30 cards drawn
Practice rhythm
When they read, how often, at what intervals. Non-mystical, immediately legible, always available.
10 readings
10.2 Where it runs
The insight engine runs entirely on device. The backend cannot compute patterns because it cannot see readings or journal entries (§16). Every statistic in §10.1 — suit distribution, arcana ratio, reversal rate, topic and mood correlation, repeated-card detection, practice rhythm — is arithmetic over a few hundred local records and runs in milliseconds in Swift. No server involvement is needed or possible.
Two implications:
	•	Insights are available offline and instantly, which is a better experience than the server-side alternative would have been.
	•	Journal theme extraction is the one exception. Extracting recurring themes from free-text entries needs language understanding. Options: on-device NaturalLanguage keyword and entity extraction (free, private, cruder), or sending consented excerpts to the AI gateway (better quality, requires the §17.1 consent). [DECISION D-10] — recommend on-device extraction in V1.2, with the AI path as an explicit opt-in upgrade, because "your journal never leaves your phone" is a stronger claim than marginally better theme detection.

For the monthly reflection (§10.4), the device computes the statistics locally and sends only the resulting aggregate numbers — counts, percentages, deviations — to the AI gateway for the written essay. Raw journal text is not required for that call, and should not be sent.

10.3 Rules
	•	No insight is surfaced before the user has 10 completed readings. Before that threshold, the Insights surface shows honest progress, never a fabricated observation.
	•	Statistical threshold: a card-derived insight surfaces only at a deviation of ≥1.5 standard deviations from the expected distribution, with the minimum sample in the table above. Journal- and mood-derived insights use a frequency threshold instead (a theme appearing in ≥30% of entries over ≥10 entries).
	•	One insight per surface. The Insights view shows the strongest current insight, not a wall of statistics.
	•	Insights state the evidence. "You've drawn Cups in 34% of your readings — well above the usual 18%." A claim without its number is a horoscope.
	•	Never manufacture significance. If nothing clears threshold, the honest state is "Nothing stands out this month — which is its own kind of answer." That copy is better than a fabricated pattern and preserves trust in every insight that does fire.
	•	Insights are descriptive, never predictive. They report what has been drawn and written; they never extrapolate.
10.4 Monthly reflection (V1.2)
Generated on the first of each month for users with ≥8 readings in the prior month. Contains: reading count, cards drawn, suit distribution against baseline, dominant topic, mood arc, recurring journal themes, and one AI-written reflective essay of 200–300 words grounded strictly in the above statistics. Delivered as a notification and rendered as a shareable long-form page — this is the highest-perceived-value artefact the product produces and a significant renewal driver.

11. Journal and data model
11.1 Journal requirements
	•	Any completed reading can become a journal entry. Entries can also exist without a reading (V1.1).
	•	Fields: reading reference, timestamp, question, spread, cards with positions and orientations, AI interpretation, conversation transcript, user note, mood, tags, favourite flag, archive flag.
	•	Operations: create, edit, search, filter, tag, favourite, archive, delete, export.
	•	Delete is real. A deleted entry is purged from primary storage within 24 hours and from backups within 30 days. This is stated in the privacy policy and honoured.
	•	Export produces a readable document (Markdown and PDF) containing the user's full history, not a JSON dump. Generated entirely on device from the local store. Premium feature, but export must also be available free on account deletion (§17.3).
	•	Free tier: unlimited entries; history and search limited to the last 30 days (§13.2).
11.2 Core entities
User · Profile · Preferences · Subscription · Deck · Card · CardMeaning · Spread · SpreadPosition · Reading · ReadingCard · AIConversation · AIMessage · JournalEntry · Mood · Tag · Insight · InsightRun · NotificationPreference · LearningProgress *(V1.2)* · Achievement *(V1.1)*

Structural requirements:
	•	`Reading` is immutable after completion. Corrections create a new record; nothing rewrites a draw.
	•	`ReadingCard` stores the orientation and position at draw time, denormalised, so later changes to spread definitions or preferences never alter history.
	•	`Deck` is a first-class entity from P0 even though only one deck ships, so that V1.1 decks require no migration.
	•	`CardMeaning` is separated from `Card` and keyed by deck and locale, so that alternative decks and translations (§18.4) do not require schema change.
	•	`InsightRun` records what was computed, when, and against what sample — so an insight can be explained and audited after the fact.
	•	Every record carries a client-generated UUID primary key, a created timestamp and a modified timestamp, assigned on device. This is what keeps the model transport-agnostic: adding a server sync adapter later (§16.6) becomes an additive change rather than a re-keying migration.
	•	No entity references a server-side user ID. Identity is the iCloud account (§16.2). Analytics uses a separate, unlinked pseudonymous install ID.
12. Content and artwork
This is the critical path
Content and artwork are the longest-lead items in the entire P0 scope and the only ones that cannot be compressed by adding engineers. They must start in week 1. Nothing else in §18 is at comparable schedule risk.
12.1 Written content
Per card, per the §11.2 `CardMeaning` schema: keywords, upright meaning, reversed meaning, love, career, money, personal growth, spirituality, symbolism, long description, artwork description for VoiceOver (§6.11), element, astrological association, numerology, related cards.
That is roughly eleven prose fields across 78 cards — about 860 written pieces, plus ~200 reflection prompts and the encyclopedia lesson copy.
Requirement
Specification
Authorship
Written or substantively edited by a named tarot writer under contract. AI-drafted-then-edited is acceptable and expected for speed; AI-generated-and-shipped is not. [DECISION D-4]
Why it matters
Principle 3.1 is undermined if the "traditional" meanings are themselves generated. Experienced readers detect subtly wrong meanings immediately and review accordingly, and those reviews are disproportionately influential in this category.
Voice
Consistent with §6.9. Reflective, non-deterministic, plain.
Estimated effort
6–8 weeks for a single experienced writer working from an AI-generated first draft, including editorial passes.
Budget
[ASSUMPTION] $8,000–15,000 for the full P0 content set.
12.2 Artwork and licensing
v1.0 deferred this to a launch-time "licensing review". That is too late — artwork is a 3–5 month lead item and the decision blocks the entire visual identity.
Option
Cost / lead time
Assessment
Public-domain 1909 RWS scans
~$0 · 2 weeks
The 1909 Pamela Colman Smith artwork is out of copyright. Fastest and cheapest, but the available scans look their age against the §6.1 editorial direction, and the visual identity would be indistinguishable from a dozen competitors.
Restored / recoloured PD scans
$3–8k · 6–8 weeks
Retouch and recolour public-domain scans to a custom palette. Good cost/quality balance. Recommended fallback.
Commissioned original deck
$25–60k · 4–6 months
A distinctive 78-card deck is the strongest differentiator available and the one thing competitors cannot copy quickly. Recommended if funded; it must start in week 1 and it sets the launch date. [DECISION D-5]
Licensed third-party deck
Varies · 2–4 months
Introduces royalty obligations and renewal risk on the core asset. Not recommended for the default deck; appropriate for V1.1 additional decks.

Trademark
"Rider-Waite" is a registered trademark held by U.S. Games Systems, Inc. The underlying 1909 artwork being in the public domain does not license the name.
Therefore: do not use "Rider-Waite" as a deck name, in App Store metadata, or in marketing. Refer to the structure as the Smith-Waite or classic 78-card tradition, which is accurate and unencumbered. Do not scan a modern retail deck — later editions carry their own copyright in the recolouring. Confirm all of this with IP counsel before art production begins, not before launch.

13. Monetisation and unit economics
13.1 Model
Freemium with an auto-renewing subscription. No ads, no consumables, no à-la-carte reading purchases — pay-per-reading would turn the product into a slot machine and contradicts principle 3.4.
13.2 Tier definitions
v1.0 specified "limited readings" without a number. That number is the single highest-leverage variable in the business model, so it is set here and treated as a testable parameter rather than a fixed truth.
Capability
Free
Premium
Daily Card + traditional meaning
Every day, forever
Every day
AI interpretation
3 lifetime, then 1 per week
Fair use (§9.4)
AI follow-up conversation
During first reading only
Fair use (§9.4)
One-card readings
3 per week
Unlimited
Three-card readings
1 per week
Unlimited
Advanced + custom spreads
—
All (V1.1)
Card encyclopedia
Complete
Complete
Journal entries
Unlimited
Unlimited
History and search
Last 30 days
Complete
Pattern insights
—
Yes (V1.2)
Monthly reflection
—
Yes (V1.2)
Export
—
Yes
Additional decks
—
Yes (V1.1)
Widgets
—
Yes (V1.2)
Cloud sync
—
Yes

The encyclopedia stays free in full. It is the acquisition surface, the review-driver, and the thing that makes the app worth keeping installed between subscriptions. Gating it would raise conversion marginally and raise uninstalls considerably.
13.3 Pricing and trial
Item
Launch value
Test range
Monthly
$8.99
$6.99 – $9.99
Annual
$47.99 (≈$4.00/mo)
$39.99 – $59.99
Lifetime
$99.99, launch window only
Optional — see caution below
Trial
7 days, payment-gated
3-day non-gated as the A/B alternative
Default selection
Annual, with the monthly equivalent stated
—

	•	Payment-gated trial is the recommendation. It converts at roughly 40–55% versus 15–25% for non-gated, and — decisively here — it caps free-tier AI spend, which is otherwise unbounded across every trial start. [DECISION D-6]
	•	Lifetime carries a real hazard in an AI product: a one-time payment against a recurring per-user inference cost. If offered at all, cap it at a fixed launch window and a fixed unit count, and model the break-even explicitly. [DECISION D-7]
	•	Regional pricing via App Store price tiers. Annual is the value anchor and the primary funnel target.
13.4 AI cost budget
v1.0 had a cost-control strategy but no numbers, alongside an "unlimited AI" promise. Both are addressed here.
Line
Value
Derivation
Annual price
$47.99

Net after Apple (Small Business, 15%)
$40.79 / yr = $3.40 / mo
Assumes <$1M annual proceeds. At 30% this becomes $2.80/mo — model both.
Monthly price, net
$7.64 / mo

Blended net revenue per subscriber
$4.67 / mo
At an assumed 70/30 annual/monthly subscriber mix
COGS target (12%)
$0.56 / subscriber / mo
The AI inference budget
Assumed median usage
12 interpretations + 20 follow-ups = 32 calls / mo

Implied blended ceiling per call
≈ $0.0175
Validate against current provider pricing before locking model tiers
Free-tier inference per install
≈ $0.02
3 lifetime interpretations. At 100k installs ≈ $2,000 — an acceptable, and now visible, CAC line item.

Payloads are assembled client-side (§9.2) and therefore carry their context on every request rather than referencing server state. Confirm the 1,500–3,000 input-token estimate against real traffic in week 15; if it runs high, tighten the history gate before tightening the model tier.
Instrument cost per user from day one. Log token counts and model tier against every request, and expose blended COGS per subscriber as a first-class dashboard metric alongside retention. Cost logging keys on the App Attest identifier, never on user content. An AI subscription product that cannot see its own margin per cohort is flying blind.
14. Paywall
14.1 Principle
The user reaches the paywall having already had a complete, genuinely good reading with real AI interpretation. The paywall's job is to name what comes next, not to manufacture urgency about what was withheld.
14.2 Trigger moments
Moment
Framing
Post-onboarding — after the first reading, interpretation, and journal prompt
Primary moment. Preceded by a preview of a locked insight so the value is concrete rather than abstract.
Free limit reached
Names the specific limit hit. "You've used this week's three readings." Never generic.
Locked feature tapped
Opens with that feature's value at the top, not a generic feature grid.
Profile → Subscription
User-initiated. Plain, comparative, no persuasion copy.

Frequency cap: a user who dismisses the paywall sees it at most twice more in the following seven days, and only at a limit-reached or locked-feature moment. Never on launch, never mid-reading, never mid-reveal, never after a crash, never more than once per session.
14.3 Screen requirements
	•	Single scrolling sheet. No carousel, no video, no countdown, no fake scarcity, no strikethrough against a price that never existed.
	•	Plan comparison legible without scrolling; annual pre-selected with its monthly equivalent shown honestly next to the annual total.
	•	Apple-required disclosures present and legible: trial length, price after trial, renewal terms, cancellation path. Links to Terms and Privacy.
	•	"Restore purchases" visible without scrolling.
	•	Close affordance is a real 44 × 44pt target and present from the first rendered frame. A delayed or hidden close button is a rejection risk and a trust cost.
	•	Value is expressed as capability, not as a feature count: "Readings that remember every one before them," not "40+ features."
15. Notifications
Type
Default
Copy direction
Daily card
On, 08:00 local, user-adjustable
Invitational and specific. "Your card is waiting." Never guilt.
Reflection reminder
Off
Evening, for users who draw but rarely journal.
Weekly reflection
On (V1.2)
Sunday evening summary.
Monthly reflection
On (V1.2)
Highest-value notification in the product.
Streak
Never sent
Per §6.12. Streaks display in Profile only.
Lifecycle / win-back
Off by default, opt-in per category
Max one per week across all lifecycle types.

	•	Permission requested only after the first reading (§7.2). Never re-prompted in the same session after a decline; a single re-ask is permitted after 14 days of active use, from a contextual entry point.
	•	Per-category toggles and a quiet-hours window in Settings.
	•	Hard cap: two notifications per day, across every category, no exceptions.

16. Technical architecture
Architectural position
All user data lives in the user's own iCloud private database. The backend holds none of it.
Readings, journal entries, moods, tags, preferences, favourites and insights are stored on device and synced through CloudKit to the user's personal iCloud account. Arcanora operates no user database, issues no user accounts, and is technically incapable of reading a journal entry.
The backend is reduced to two stateless jobs: serving card content, and proxying AI requests. It is a content CDN with an inference gateway attached, not an application server.
16.1 Division of responsibility
Data
Where it lives
Notes
Readings, cards drawn, orientations
CloudKit private DB
Immutable once written (§8.1)
Journal entries, notes, moods, tags
CloudKit private DB
Never transits our infrastructure except as consented AI context
Preferences, favourites, onboarding answers
CloudKit private DB

Computed insights
On device
Recomputed locally; cached in CloudKit for cross-device consistency
Subscription entitlement
StoreKit 2 / RevenueCat
Server-validated; keyed to the App Store account
Card content, meanings, artwork
Backend + CDN
Versioned bundle, bundled at install and updated over the air
Spread definitions
Backend + CDN
Data, not code (§8.3), so new spreads ship without a release
AI interpretation and follow-up
Backend gateway
Stateless. Nothing is persisted after the response is returned.
Safety classification
Backend gateway
Runs in-request; no retention
Crisis resource lists
Backend + CDN
Per market, updatable without a release (§9.5)
Analytics events
Backend
Pseudonymous install ID, no content, unlinked to iCloud identity
Remote config / feature flags
Backend

16.2 Client
Layer
Choice
Notes
UI
SwiftUI, iOS 17+
Swift Concurrency throughout
Local store
SwiftData or Core Data
Source of truth for all reads. The UI never waits on CloudKit.
Sync
`NSPersistentCloudKitContainer` (private database)
Automatic mirroring. Custom merge policy required — see §16.4.
Identity
iCloud account
No sign-up, no password, no account system to build or breach
Payments
StoreKit 2 + RevenueCat
Server-side receipt validation remains mandatory
Insight engine
Native Swift, on device
§10.2
AI context assembly
On device
§9.2
Content cache
Bundled JSON + artwork, delta-updated
Full offline capability (§16.5)

[DECISION D-8, revised] With iCloud as the identity, there is no account creation step at all. Onboarding completes straight into a working app. Sign in with Apple is no longer required for sync and should be dropped from P0 unless a future server-side account becomes necessary.
16.3 Backend
A single stateless service, deliberately small. What v2.0 specified as eight services is now two endpoints and a bucket.
	•	Content API — versioned card content, meanings, spread definitions, reflection prompts, crisis resources. Cacheable, CDN-fronted, identical for every user. Effectively a static bundle with an update manifest.
	•	AI gateway — receives a fully-assembled context payload, applies the §9.5 safety layer to input and output, routes to the appropriate model tier (§9.3), streams the response back over SSE, logs token counts and cost, and retains nothing.
	•	Analytics ingestion — events only, no content, keyed to a pseudonymous install ID that is never linked to the iCloud identity.
	•	No user database, no auth service, no session store, no journal service, no sync service. The Postgres instance now holds card content and operational data only, and could plausibly be replaced by versioned files in object storage.

Abuse control becomes mandatory, not optional
Without user accounts, the AI gateway has no natural per-user key — and an unauthenticated endpoint that proxies a paid inference API is an open invitation. This was a nice-to-have in v2.0; under this architecture it is a launch blocker.
Require Apple App Attest on every AI gateway call, binding requests to a genuine, unmodified instance of the app on real hardware. Rate-limit on the App Attest key ID plus the RevenueCat app user ID, per §9.4. Alert on any key exceeding 3× the premium ceiling.
16.4 Sync behaviour and conflicts
	•	CloudKit is eventually consistent. Propagation is typically seconds but can be minutes, and is not guaranteed. Every write is therefore local-first and optimistic; the UI reflects the local store immediately and never blocks on a sync round trip (§6.7).
	•	Readings are immutable, so they cannot conflict. Only journal note text, tags, mood and preferences are mutable.
	•	The default last-writer-wins merge is not acceptable for journal note text. Implement a custom `NSMergePolicy` that retains both versions with a timestamped divider when concurrent edits are detected. Losing a journal entry to a silent merge is an unrecoverable trust failure, and it is exactly the failure CloudKit will produce by default.
	•	Sync state is visible but quiet — a small indicator in Journal, never a modal, never a blocking spinner.
	•	Respect CloudKit record limits: 1 MB per record, assets stored separately. Journal notes are unbounded in the UI but should chunk beyond 400 KB.
16.5 Degraded and offline states
Condition
Behaviour
No network
Draws, reveals, traditional meanings, encyclopedia, history, journal read and write all fully functional. AI entry points disabled with the reason stated. A reading drawn offline retains a persistent "Interpret this" action.
Not signed in to iCloud
Local-only mode. Everything works; nothing syncs. Communicated once, plainly, at first journal save — "Your readings are saved on this device. Sign in to iCloud to keep them across devices" — and thereafter only as a quiet indicator in Journal. Never a blocking wall, never repeated nagging.
iCloud storage full
Writes continue locally and queue. A single, dismissible, non-modal notice explains the situation and links to Settings. Data is never dropped.
iCloud Drive disabled for the app
Treated identically to local-only mode.
Account switched
CloudKit surfaces a new container. Prior local data is retained on device and remains readable, but is not migrated into the new account.
Subscription check offline
Cached entitlement honoured for 7 days, then degrades to free without data loss.

[ASSUMPTION] Roughly 5–10% of users will hit local-only mode at some point. The mode must be genuinely complete, not a degraded shell — a user who never signs in to iCloud should still have an excellent app.
16.6 What this costs, and the exit path
Gained
	•	A privacy claim no competitor can match, and one that is literally true rather than a policy promise: your journal is in your iCloud, and we cannot read it. This is a marketing asset (§17.4), not just a compliance posture.
	•	GDPR exposure drops sharply. We are not a controller for journal content at rest; Apple is the user's processor. The Article 9 problem narrows to the consented AI path alone (§17.1).
	•	No auth system, no user database, no sync service to build, secure, scale, or breach. There is no user data to lose in an incident because there is none held.
	•	Storage cost is zero to us — it counts against the user's iCloud quota.
	•	Roughly 3–4 weeks of backend work removed from P0 (§18.1).
Given up
	•	Server-side draw recording (§8.1) — accepted, with reasoning.
	•	Server-side analytics joined to content. Cohort analysis can use event data only; we can never ask "which cards correlate with retention" against real readings. Instrument aggregate, content-free events carefully at launch, because this data cannot be recovered retrospectively.
	•	Cross-platform. CloudKit is Apple-only. This is now a deliberate one-way door (§1.3).
	•	Some operational visibility. Support cannot inspect a user's data to diagnose an issue. Build a user-initiated, redacted diagnostic export instead.

Exit path
The phrase "for now" in the brief is taken seriously. Should a server-side store become necessary — for Android, for a web client, or for server-side intelligence — the migration is an additive sync adapter, not a rewrite, provided two rules hold from day one:
	•	Every record carries a client-generated UUID and created/modified timestamps (§11.2), so records can be replayed to a server without re-keying.
	•	The app talks to a local repository protocol, never to CloudKit APIs directly from feature code. Swapping or adding a backend then touches one layer.
Both are cheap now and expensive to retrofit. They are P0 requirements.

17. Privacy, security and compliance
The architecture is the privacy policy
Journal entries in this product will routinely contain material about health, sexuality, relationships, belief and mental state — very likely special category data under GDPR Article 9.
Under the §16 architecture, that data never reaches our infrastructure at rest. This does not eliminate the obligation; it narrows it decisively to one surface: the consented AI path, where excerpts leave the device for interpretation. That surface must be handled with the full Article 9 rigour that would otherwise have applied to everything.
17.1 Requirements
	•	Explicit, granular, separately-declinable consent for sending journal excerpts and reading history to the AI provider for personalisation. Requested at the first moment it would apply, not buried in onboarding. Declining leaves the entire app working — it disables only the history and journal layers of §9.2.
	•	Zero-retention agreement and a DPA with the model provider, confirmed in writing: prompt content is not retained, logged beyond the request, or used for training.
	•	No training on user content, first- or third-party, under any consent state.
	•	The AI gateway persists nothing. Request payloads are held in memory for the duration of the call. Only token counts, model tier, latency and cost are logged — never content, never prompts.
	•	No third-party tracking SDKs, no ad SDKs, no data sale, no ATT prompt — because there is nothing to track. This yields an unusually clean App Store privacy label.
	•	TLS 1.3 in transit. At rest, data is protected by iOS Data Protection on device and by Apple's encryption in CloudKit.
	•	App Attest on all gateway calls (§16.3).
	•	No administrative access to user content exists, because no user content is held. State this plainly rather than describing access controls for data we do not have.
17.2 User controls
	•	Face ID / passcode lock on the Journal tab — visible, discoverable toggle. Journal content is excluded from the app switcher snapshot when locked.
	•	Delete a single entry, delete all journal content, or delete everything, each independently reachable in Settings.
	•	Export full history before deletion, offered automatically in the deletion flow.
	•	Settings → Privacy shows, in plain language, exactly what leaves the device and when — with a live example of a recent AI payload. Under this architecture that screen is a genuine selling point rather than a legal disclosure, and it should be designed as one.
	•	A master toggle to disable AI personalisation entirely, reverting to card-only interpretation.
17.3 Deletion
In-app, no support ticket (an App Store requirement). Deletion purges the local store and the CloudKit private zone. Users are told plainly what this does and does not cover: it removes the data from the app and from their iCloud, and it may persist in the user's own iCloud or device backups until those rotate — which is Apple's retention, under the user's control, and should be described honestly rather than glossed. Export is offered first.
There is no server-side deletion request to process, because there is no server-side copy.
17.4 App Store considerations
	•	Age rating: 17+ [ASSUMPTION] — occult themes plus open-ended AI conversation. Confirm against current guidelines before submission.
	•	Metadata claims: avoid "predict", "fortune", "psychic" and "spiritual guidance" in title, subtitle and keywords. Position as reflection and journaling. The v1.0 keyword list included "spiritual guidance" — remove it.
	•	Lead with privacy in the listing. "Your readings stay in your iCloud" is a differentiating, verifiable claim in a category where competitors upload everything, and it directly serves the intimacy of the journaling use case. Use it in the subtitle and the first screenshot.
	•	AI disclosure required in the listing and in-app.
	•	Subscription terms, privacy policy and restore path reachable from the paywall.
	•	Keyword and competitive metadata research redone in the two weeks before submission.

18. Release plan
[ASSUMPTION] Team: 2 iOS engineers, 1 backend engineer, 1 product designer, 1 PM (0.5), 1 contract tarot writer, 1 contract illustrator. Timeline scales roughly linearly with iOS headcount; content and artwork do not scale and set the floor.
18.1 P0 timeline
Weeks
Design
iOS
Backend
Content
1–2
Design system, motion prototypes
Project setup, draw engine, CloudKit schema
Content API scaffold, App Attest
Art direction + illustrator brief. Critical path starts now.
3–6
Reading flow, reveal, onboarding
Reveal animation, reading flow, sync
AI gateway, streaming, safety layer
Card meanings — Major Arcana
7–10
Journal, encyclopedia, paywall
Journal, merge policy, encyclopedia
Content delivery, crisis lists
Card meanings — Minor Arcana
11–14
States, empty/error, accessibility pass
Subscription, local-only mode, offline
Receipt validation, analytics, cost logging
Reflection prompts, VoiceOver descriptions
15–16
Polish, App Store assets
Integration, performance
Load testing, cost instrumentation
Editorial pass
17–18
—
Internal beta, bug burn-down
Monitoring, alerting
Artwork integration
19
—
TestFlight external beta
—
—
20
—
Submission and launch
—
—

If commissioned original artwork is chosen (D-5), the illustration lead time of 4–6 months becomes the binding constraint and launch moves to approximately week 26. Decide this in the first two weeks; it is the single largest schedule lever in the plan.

The CloudKit architecture (§16) removes roughly 3–4 weeks of backend work — no auth, no user database, no sync service — while adding perhaps 1–2 weeks of iOS work for the on-device insight engine, client-side context assembly, the custom merge policy, and local-only mode. Net effect is a modest improvement, front-loaded onto the backend track, which is not the critical path. Content and artwork remain the constraint.
18.2 Scope by release
Release
Scope
P0
78-card deck · Daily Card · one-card and three-card readings · reversals · AI interpretation · AI follow-up · clarification cards · journal with notes, mood, tags and search · complete encyclopedia · onboarding · authentication · subscription · notifications · analytics · settings · offline · accessibility
V1.1 (+6 wks)
Celtic Cross and advanced spreads · custom spread builder · second deck · reading statistics · streak display · favourites · share cards · standalone journal entries
V1.2 (+10 wks)
Pattern insights · monthly reflection · widgets · learning lessons · quizzes · card mastery · light theme · export
V2
Card scanner · voice reading · dream journal and interpretation · astrology integration · numerology · moon phases · iPad
V3
Shared and couple readings · community spreads · marketplace · Apple Watch · Android
18.3 Prioritisation
Feature
Pri
Value
Complexity
Note
Daily Card
P0
Very high
Medium
Not "low" — determinism, timezone and offline cases (§8.2) are the work
One / three-card reading
P0
Very high
Medium

Reveal animation + haptics
P0
Very high
Medium
The differentiator users will screenshot
AI interpretation (streamed)
P0
Very high
High
Streaming, safety layer and fallback all in scope
AI follow-up
P0
High
Medium

Journal
P0
High
High
Not "medium" — search, tags, sync, offline, conflict merge
Encyclopedia
P0
High
Medium
Complexity is content, not code
Subscription
P0
Very high
High
Not "medium" — validation, restore, grace, refunds, entitlement
CloudKit sync + merge policy
P0
High
Medium
Custom merge for journal text (§16.4) is the non-obvious part
Local-only mode
P0
Medium
Medium
Must be complete, not a shell (§16.5)
App Attest on AI gateway
P0
High
Low
Launch blocker — the gateway is otherwise an open proxy
Card content (78 × 11 fields)
P0
Very high
Very high
Critical path
Artwork
P0
Very high
Very high
Critical path
Advanced + custom spreads
P1
High
Medium
Cheap if spreads are data (§8.3)
Pattern insights (on-device)
P1
Very high
Medium
Simpler than v2.0 assumed — local arithmetic, no server (§10.2). Requires §10 data captured from P0 day one.
Monthly reflection
P1
High
Medium
Strong renewal driver
Widgets
P1
Medium
Medium

Learning + quizzes
P1
Medium
High
Mostly a content cost
Card scanner
P2
Medium
Very high
A computer-vision project across arbitrary deck art, not a feature
Astrology
P2
High
High

Marketplace
P3
High
Very high
Payments, trust, moderation

Instrument §10's data requirements in P0 even though insights ship in V1.2. A user who joins at launch should have twelve months of usable pattern data by the time the feature arrives; retrofitting it later loses that cohort entirely.
18.4 Localisation
Western Europe is a named market but is not P0. Localisation requires translating ~860 content fields per locale, adapting AI output language and register, localising App Store metadata, and sourcing per-market crisis resources (§9.5). Treat as a V1.2 workstream with its own budget. `CardMeaning` is locale-keyed from P0 (§11.2) and served from the content API, so a new locale ships without an app release.

19. Risks
Risk
Impact
Likelihood
Mitigation
Artwork decision slips past week 2
Launch slips by months
High
Force D-5 in week 1. Restored PD scans are the pre-approved fallback.
AI COGS exceeds budget
Margin collapse at scale
Medium
Per-request cost logging from day one (§13.4); fair-use ceiling shipped at launch, not retrofitted
Pattern insights underwhelm at V1.2
The stated moat fails to materialise
Medium
§10 thresholds and minimum-sample gates; honest "nothing stands out" state; journal-derived signal as the primary source
Content quality criticised by experienced readers
Damaging early reviews
Medium
Named human tarot editor (D-4); beta with 10–15 experienced readers in week 19
App Store rejection on metadata or age rating
1–3 week launch delay
Medium
Pre-submission metadata review (§17.4); avoid prediction language throughout
GDPR exposure on journal content
Regulatory and reputational
Low
Sharply reduced by §16 — data is not held at rest. Article 9 consent, DPA and zero-retention now cover the AI path only.
A safety failure in AI output reaches a user in crisis
Severe — human and reputational
Low
Input and output screening, crisis routing, suppression of interpretation on self-harm signals (§9.5). Red-team before launch.
Sync conflict loses journal content
Unrecoverable trust loss
Medium
Raised from low: CloudKit's default merge is last-writer-wins and will silently discard text. Custom merge policy (§16.4) is mandatory, and must be explicitly tested with concurrent multi-device edits.
AI gateway abused as an open proxy
Uncapped inference spend
Medium
App Attest required on every call from launch (§16.3); per-key rate limits and spend alerting
User never signs in to iCloud
History lost on device change; support burden
Medium
Local-only mode is fully functional (§16.5); a single honest explanation at first journal save, no nagging
CloudKit sync latency or outage
Cross-device staleness
Low–Medium
Local store is source of truth; nothing in the UI blocks on sync. Outages degrade to local-only.
Loss of server-side analytics on content
Cannot analyse readings against retention
Certain — accepted
Instrument aggregate, content-free events thoroughly at launch. This data cannot be recovered retrospectively.
Reveal animation feels tedious by day 30
Core-loop fatigue
Medium
Tap-through from day one; measure skip rate and shorten if it exceeds 40%
Trial gating suppresses top-of-funnel
Lower subscriber volume
Medium
A/B against 3-day non-gated in month 2 (D-6)
20. Open decisions
These block or shape work downstream and each needs an owner and a date. Recommendations are given; none are settled.
ID
Decision
Recommendation
Needed by
D-1
Light theme in P0?
No — dark only. Light in V1.2.
Week 1
D-2
Licensed display serif, or system-only?
Licence one display serif; budget $800–2,500.
Week 2
D-3
Fair draw or weighted draw?
Fair and uniform, disclosed in Settings. §10 is built for it.
Week 2 — blocks §10
D-4
Human-authored card content, or AI-generated?
AI-drafted, human-edited by a named tarot writer.
Week 1 — blocks content start
D-5
Commissioned artwork, or restored public-domain?
Commission if funded — it is the strongest available differentiator. Otherwise restore PD scans.
Week 1 — sets the launch date
D-6
Payment-gated trial?
Yes, 7 days gated. A/B the alternative in month 2.
Week 10
D-7
Offer a lifetime tier?
Only in a capped launch window, with break-even modelled against inference cost.
Week 12
D-8
Require an account before the first reading?
Resolved by §16 — iCloud is the identity. No account step exists. Drop Sign in with Apple from P0.
Closed
D-9
On-device retrieval: keyword matching or embeddings?
Keyword and structured matching in P0; revisit embeddings in V1.2 if quality disappoints.
Week 5
D-10
Journal theme extraction: on-device or via AI gateway?
On-device. "Your journal never leaves your phone" outranks marginally better theme detection.
Week 12 — blocks V1.2 insights

21. Acceptance criteria (P0)
v1.0's acceptance criteria were feature checklists. These are written as testable conditions including failure paths, because the failure paths are where this product will actually be judged.
21.1 Daily Card
	•	Given a user who has not drawn today, when they open Home, then the Daily Card module shows an undrawn state with a single primary action, within 1.0s p50 of cold start.
	•	When they tap Draw, then the §6.6 sequence completes in 1,800ms ±50ms regardless of network state, and the AI request is dispatched at beat 2.
	•	When the reveal completes, then the card name and full traditional meaning are visible with zero network dependency.
	•	When the AI request succeeds, then the personal interpretation streams beneath the traditional meaning under its own heading, first token within 2.8s p95.
	•	When the AI request fails or times out at 20s, then the screen remains complete and valid, and an inline retry appears. No error dialog is shown, and the reading is still saveable.
	•	When the app is killed mid-reveal and relaunched, then the same card is shown, already revealed, with an option to replay the animation.
	•	When the user has already drawn today, then no re-draw affordance exists anywhere in the UI.
	•	When the device timezone changes after drawing, then no additional card is granted for that reading day (§8.2).
	•	When Reduce Motion is enabled, then the cross-fade path runs with identical timing anchors and identical haptics.
	•	When VoiceOver is active, then the card announces as "{name}, {orientation}" followed by the artwork description, and the reveal does not steal focus mid-announcement.
21.2 Reading with AI interpretation
	•	Given a completed reading, when the user opens the follow-up sheet, then the drawn cards remain visible above the conversation at the medium detent.
	•	When the user asks a follow-up, then the response references only the cards already drawn and never introduces a new card.
	•	When the user requests a clarification card, then it is drawn through the §8 engine, revealed with the full animation, and permanently labelled "Clarification" in the reading record.
	•	When any AI turn completes, then the original reading's cards, positions, orientations and initial interpretation are byte-identical to before.
	•	When the input classifier detects self-harm signals, then no tarot interpretation is generated, the support response is shown instead, and this path is available to free users.
	•	When the user is offline, then AI entry points render disabled with a stated reason, and a persistent "Interpret this" action remains on the reading for use after reconnection.
	•	When a free user exhausts their AI allowance, then the paywall opens naming the specific limit reached.
21.3 Journal
	•	When the user saves a note, then the composer dismisses in under 100ms perceived, with the write committed locally and synced in the background.
	•	When the same entry is edited offline on two devices, then both versions are retained with a timestamped divider. No note text is discarded.
	•	When the user searches, then results cover notes, questions, card names and tags, and return within 200ms for a local corpus of 1,000 entries.
	•	When the user deletes an entry, then it is removed from primary storage within 24 hours and confirmed in the UI immediately.
	•	When the Journal tab is locked and Face ID fails, then a passcode fallback is offered and no journal content is visible in the app switcher snapshot.
	•	When a free user opens history older than 30 days, then entries are visible but truncated with a legible lock state, never absent.
21.4 Sync and local-only mode
	•	Given a signed-in iCloud account, when a reading is saved on device A, then it appears on device B without user action, and neither device blocks its UI awaiting the sync.
	•	When the same journal note is edited offline on two devices and both reconnect, then both versions are present with a timestamped divider. No note text is discarded under any sync path. This case must have an automated test.
	•	Given a user not signed in to iCloud, when they use the app, then every feature except cross-device sync works normally, and the explanation appears exactly once, at first journal save.
	•	When iCloud storage is full, then writes continue to the local store, sync queues, and the user sees one dismissible non-modal notice. No write is dropped.
	•	When the app is deleted and reinstalled with the same iCloud account, then the full history restores.
	•	When an AI gateway request arrives without a valid App Attest assertion, then it is rejected before any model call is made.
	•	When the user declines AI personalisation consent, then no journal or history content leaves the device, and interpretation continues using the reading and profile layers only.
21.5 Subscription
	•	When a trial starts, then entitlement is granted only after server-side receipt validation.
	•	When the app is offline, then cached entitlement is honoured for 7 days, after which the tier degrades to free without data loss.
	•	When the user taps Restore, then prior purchases restore on a fresh install with no account required beyond the original Apple ID.
	•	When a subscription lapses, then all journal entries and readings remain intact and visible within free-tier limits. Nothing the user wrote is ever deleted for non-payment — and under §16 it is in the user's own iCloud regardless.
	•	When the paywall is dismissed, then it is not shown again in that session, and at most twice more within seven days.


End of document. Open decisions in §20 require owners and dates before engineering kickoff.
