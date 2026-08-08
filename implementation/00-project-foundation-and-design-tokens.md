# Project foundation & design tokens

## PRD references
§6.1 Design thesis, §6.2 Colour system, §6.3 Typography, §6.4 Geometry/spacing/layout,
§6.5 Core components. `docs/PRD-reference.md` lines ~183–343.

## Goal
Stand up the Xcode project conventions and a single source of truth for color, type,
spacing, and the small shared component library that every later screen inherits from.
Nothing user-facing ships from this file — it's the substrate everything else is built on.

## Prerequisites
None. This is the first file to execute against the existing bare `Arcanora.xcodeproj`
(currently just `ArcanoraApp.swift` and `ContentView.swift`).

## Scope
In scope: color tokens, type scale, spacing scale, geometry constants, motion duration/
easing token *values* (the reveal sequence itself is built in file 04), and the five
components in §6.5 that have no screen-specific behavior yet (Card Face, Card Back,
Primary/Secondary/Text Button, Question Field shell, Interpretation Block shell, Insight
Card shell, Mood Selector shell, Sheet, Empty State).
Out of scope: screen layouts, navigation/tab bar wiring (touched lightly for the 5-tab
shell only), motion sequencing (file 04), any data-backed component behavior.

## Data model touched
None.

## Implementation steps
1. Confirm/set deployment target iOS 17.0, SwiftUI lifecycle, Swift Concurrency enabled.
2. Create `Arcanora/DesignSystem/` group with these files:
   - `Color+Tokens.swift` — one static token per row in the §6.2 table below, as
     `Color` extensions namespaced `Color.surfaceVoid`, `Color.surfaceRaised`,
     `Color.surfaceCard`, `Color.surfaceHairline`, `Color.textPrimary`,
     `Color.textSecondary`, `Color.textTertiary`, `Color.accentGold`,
     `Color.accentGoldDim`, `Color.accentBurgundy`, `Color.accentVerdigris`,
     `Color.statusError`. Add them to `Assets.xcassets` as named colors too (dark-only —
     no light variant needed per D-1) so they're usable from Interface Builder/previews.
   - `Typography+Tokens.swift` — a `Font` extension per row of the §6.3 type scale
     (`.ritual`, `.title1`, `.title2`, `.bodyRead`, `.bodyUI`, `.caption`, `.overline`),
     each built from the specified family + mapped to the specified Dynamic Type text
     style via `.font(.system(...))` / custom font registration for the display serif.
     Do NOT hard-code point sizes outside this file — every other file must reference
     these tokens.
   - `Spacing+Tokens.swift` — `enum Spacing { static let xs: CGFloat = 4; ... }` for the
     9-step scale (4/8/12/16/24/32/48/64/96), plus `screenMargin: CGFloat = 20` and
     `ritualMargin: CGFloat = 32`.
   - `Geometry+Tokens.swift` — `cardAspectRatio: CGFloat = 1.72` (width:height), corner
     radii per component (`cardRadius = 10`, `sheetRadius = 24`, `buttonRadius = 12`,
     `chipRadius = 8`, `inputRadius = 12`), `minTouchTarget: CGFloat = 44`.
   - `Motion+Tokens.swift` — duration/curve constants only (`instant = 0.12s`,
     `quick = 0.22s`, `standard = 0.32s`, `deliberate` spring params, `ritual` spring
     params). File 04 consumes these; do not build the reveal sequence here.
3. Register the licensed/chosen display serif font (§6.3, [DECISION D-2] — until decided,
   stub with a bundled placeholder or fall back to `.serif` system font and leave a
   `// TODO(D-2)` marker) via `Info.plist` `UIAppFonts` + `Font.custom`.
4. Build shared components in `Arcanora/DesignSystem/Components/`:
   - `CardFaceView.swift` — takes artwork image + `isReversed: Bool`, renders at
     `cardAspectRatio`, `cardRadius`, 0.5pt hairline at 12% cream opacity; reversed state
     rotates 180° AND renders a burgundy hairline + "Reversed" overline (never rotation
     alone — accessibility requirement carried forward to file 19).
   - `CardBackView.swift` — single static back design, no animation logic here.
   - `PrimaryButton.swift`, `SecondaryButton.swift`, `TextButton.swift` — per §6.5 specs
     (52pt full-width gold fill / ghost hairline / gold label no container), each
     enforcing `minTouchTarget`.
   - `QuestionFieldShell.swift` — multiline auto-growing 1→4 lines, serif input, no
     visible box until focus. Placeholder text wiring happens in file 07.
   - `InterpretationBlockShell.swift` — serif body container capped at 68-character
     measure (compute via `.frame(maxWidth:)` tied to type size, not a hard pixel width).
   - `InsightCardShell.swift`, `MoodSelectorShell.swift` (8 labelled options, 2-row grid,
     labels always visible), `AppSheet.swift` (detented bottom sheet wrapper),
     `EmptyStateView.swift` (centred serif line + one action, no illustrations).
5. Set up the 5-tab shell in `ContentView.swift`/`ArcanoraApp.swift`: Home, Read, Journal,
   Learn, Profile — standard `TabView` with translucent material, no custom floating bar.
   Each tab's root view can be a placeholder `Text` until its own file (06, —, 13, 14, —)
   fills it in.
6. Add a SwiftUI preview file that renders every token and component in one canvas
   (`DesignSystemPreview.swift`) so future files/reviewers can visually sanity-check
   tokens without hunting through the app.

## Key specs to honor
Colors (hex): void `#0A0A0C`, raised `#141418`, card `#1C1C21`, hairline `#2C2C33`,
text/primary `#F2EDE3`, text/secondary `#B5AFA2` (7.1:1 on void), text/tertiary `#7C766B`
(4.6:1 — floor, nothing dimmer ships), gold `#C9A227`, gold-dim `#8C6F2A`, burgundy
`#7A2B3D`, verdigris `#4E6B5A`, error `#B4544E`. No gradients in chrome — only within card
artwork and the reveal-glow overlay. No drop shadows anywhere — elevation is tint only
(void → raised → card). Gold is scarce: one gold element per screen region. All text pairs
must meet WCAG AA 4.5:1. Type scale: Ritual 40/46 display serif largeTitle; Title1 30/36
display serif title1; Title2 22/28 display serif title2; Body Read 17/27 reading serif
(New York) body; Body UI 16/22 SF Pro Text body; Caption 13/18 SF Pro Text caption1;
Overline 11/14 SF Pro Text caption2 with +0.08em tracking, all-caps. Base spacing unit 4pt.
Card aspect ratio fixed at 1:1.72 everywhere. Touch targets ≥44×44pt with 8pt minimum
separation.

## Acceptance criteria
- Given the app launches, when any screen renders text, then it uses only the tokenized
  fonts (no hard-coded point sizes anywhere in the codebase — grep for `.system(size:`
  outside `Typography+Tokens.swift` should return nothing).
- Given any two adjacent components, when touch targets are measured, then each is
  ≥44×44pt with ≥8pt separation.
- Given a reversed `CardFaceView`, when rendered, then it shows the burgundy hairline and
  "Reversed" overline, not rotation alone.
- Given the color tokens, when checked against WCAG AA, then text/secondary and
  text/tertiary both clear 4.5:1 on `surface/void`.
- Given Dynamic Type is set to any size through AX5, when the type-scale tokens are used,
  then layouts reflow without truncation (full reflow behavior is verified in file 19;
  this file just ensures the tokens are Dynamic-Type-native).

## Open decisions
[DECISION D-1] Dark-only for P0 confirmed — do not build a light color set.
[DECISION D-2] Display serif licensing unresolved — stub per step 3 until decided; budget
~$800–2,500 once a font is chosen.
