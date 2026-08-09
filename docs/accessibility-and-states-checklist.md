# States & accessibility checklist (file 19)

PRD source: §6.10 States, §6.11 Accessibility (`docs/PRD-reference.md` lines ~495–520).

**How to use this doc:** re-run every item below against any screen that's new or has
changed, not just once at the end of a project phase. Each row in the per-screen table is a
pass/fail judgment as of this pass (2026-08-09); a "fail (tracked)" entry has a reason and,
where practical, an issue to fix later — it is not silently accepted. Two checks are
automated and will fail CI on regression (`ArcanoraTests/AccessibilityAndStatesStructuralTests.swift`):
empty-state copy phrasing, and gold-on-body-text contrast. Everything else here is a manual
audit checklist — VoiceOver behavior, Dynamic Type reflow, and Reduce Motion in particular
need real device/simulator verification, not just code inspection, before shipping.

## The checklist items

**Six states (§6.10)** — every screen needs all six explicitly designed, not defaulted:
1. **Loading** — skeleton matching final geometry, no spinner in the core loop (reading
   flow / journal / encyclopedia), no branded loading animation.
2. **Empty** — one serif line, an invitation not an absence, one action.
3. **Partial** — AI text missing/truncated looks intentional, traditional meaning stands
   alone, quiet retry beneath.
4. **Offline** — persistent unobtrusive banner; encyclopedia/history/journal/draw stay
   fully functional; AI entry points disabled-with-reason, never hidden.
5. **Error** — inline, in place, never a system alert for a recoverable failure; states
   what happened then what to do.
6. **Locked (premium)** — value legible (blurred/truncated, not absent); tapping opens the
   paywall with context on what was locked.

**Accessibility (§6.11):**
7. VoiceOver: every card announces "{name}, {orientation}" then its P0 artwork description.
8. Reversal always has a text label + burgundy indicator, never rotation alone.
9. Dynamic Type through AX5: reflow, never truncate; reveal screen scrolls at accessibility sizes.
10. Reduce Motion / Reduce Transparency fully honored everywhere motion/transparency appears.
11. Contrast: WCAG AA everywhere; gold on void verified at used sizes; gold never on body/reading text.
12. No color-only meaning anywhere (mood selection, insight sentiment).
13. Full keyboard + Voice Control operability for the journal composer.
14. Haptics/sound never the sole carrier of information.

## Screen-by-screen pass/fail

| Screen | 1 Loading | 2 Empty | 3 Partial | 4 Offline | 5 Error | 6 Locked | 7–8 VoiceOver/reversal | 9 AX5 | 10 Motion/Transparency | 11 Contrast | 12 Color-only | 13 Keyboard/VC | 14 Haptics |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Home (`HomeView`) | Pass — redacted skeleton on the daily-card module | n/a (never empty) | n/a | Pass — app-wide `StatusBanner` | Pass (draw error surfaces inside the flow, not here) | n/a | Pass | Pass (simple VStack layout) | n/a | Pass | n/a | n/a | n/a |
| Reading flow — Question (`QuestionFramingStepView`) | n/a | n/a | n/a | n/a | n/a | n/a | n/a | Pass — field grows to 12 lines at AX5 | n/a | Pass | n/a | n/a | n/a |
| Reading flow — Draw (`DrawStepView`) | n/a | n/a | n/a | n/a | **Fixed this pass** — inline "Couldn't draw right now. Tap to try again." on a failed local write | n/a | n/a | Pass | n/a | Pass | n/a | n/a | Pass — deck tap has no haptic of its own; the reveal's haptics are visual-paired (see file 04) |
| Reading flow — Reveal (`RevealSequenceView`/`RevealStepView`) | n/a (instant, local) | n/a | n/a | n/a | n/a | n/a | Pass — label + value carries name/orientation + artwork description | **Fixed this pass** — `ScrollView` at accessibility sizes (single- and multi-card); previously entirely missing | Pass (file 04, cross-fade path); confirmed via code, **manual on-device VoiceOver verification of "doesn't steal focus mid-announcement" still recommended before ship** | Pass | n/a | n/a | Pass — every haptic paired with a visual state change (file 04's own table) |
| Reading flow — Interpretation (`InterpretationStepView`) | n/a | n/a | Pass — traditional meaning stands alone, quiet retry on timeout | Pass — AI entry points disabled-with-reason, never hidden | **Fixed this pass** — Encyclopedia entry point now passes `onPaywallTriggered` through instead of a dead-end alert | Pass — follow-up gated with named context | Pass (this pass wired names + descriptions into the artwork row) | Pass | n/a | Pass | n/a | n/a | n/a |
| AI Conversation sheet | n/a | n/a | n/a | Pass — offline reason stated | Pass — inline error text | n/a | Pass | **Fail (tracked)** — compose field now grows to 12 lines at AX5 (fixed this pass); transcript layout itself not independently re-verified at AX5 | n/a | Pass | n/a | n/a | n/a |
| Journal timeline | n/a | **Fixed this pass** — was "Your journal is empty..."; now "Your readings will gather here." + a real "Draw a card" action | n/a | Pass (no network dependency) | **Fail (tracked)** — several `try?`-swallowed repository calls have no failure UI (low risk, local Core Data) | **Fixed this pass** — locked-row tap now routes to the paywall via `onPaywallTriggered`, falling back to the existing alert only when no presenter is wired | Pass (cards in row thumbnails; full detail view fixed this pass) | Pass | n/a | Pass | Pass — mood presence dot pairs a fixed color with an `accessibilityLabel`, not a differentiated color code | n/a | n/a |
| Journal composer (`JournalComposerSheet`) | n/a | n/a | n/a | n/a | **Fixed this pass** — failed save keeps the sheet open with an inline message instead of silently discarding the note | n/a | n/a | Pass (`4...20` line range already generous) | n/a | Pass | Pass — mood/tag selection has a visible label already; **fixed this pass** — added `.accessibilityAddTraits(.isSelected)` so VoiceOver announces selection, not just color | Pass — every control is a genuine `Button`/`TextField`; **fixed this pass** — added an explicit Cancel toolbar button (previously swipe-to-dismiss only) | n/a |
| Journal entry detail | n/a | n/a | n/a | n/a | n/a | n/a | Pass (fixed this pass — cards now carry name + artwork description) | Pass | n/a | Pass | n/a | n/a | n/a |
| Encyclopedia browse | Pass (synchronous local read, nothing to skeleton) | Pass — "Search all 78 cards by name." / softened this pass to "Nothing matches… try another name." | n/a | Pass (no network dependency) | n/a | n/a | Pass (fixed this pass — grid + related cards) | **Fail (tracked)** — card-name caption still `.lineLimit(2)`; long names can truncate at AX5 (VoiceOver unaffected, the accessible label is separate) | n/a | Pass | n/a | n/a | n/a |
| Card detail | n/a | Pass — softened "isn't available yet" copy to route through `EmptyStateView` | n/a | Pass | n/a | **Fixed this pass** — "Read with this card" now threads `onPaywallTriggered` through instead of falling back to a placeholder/alert | Pass (fixed this pass) | Pass | n/a | Pass | n/a | n/a | n/a |
| Paywall | **Fail (tracked)** — `ProgressView()` for plan loading; not "core loop" per the PRD's narrow definition, but still worth a skeleton for consistency | n/a | n/a | n/a | Pass — inline error footer, never an alert | Pass — the screen itself *is* the Locked-state destination; blurred/legible locked-insight preview | n/a | n/a | n/a | Pass | n/a | n/a | n/a |
| Notifications settings | n/a | n/a | n/a | n/a | Pass (inline banner for denied/not-determined) | n/a | n/a | Pass | n/a | Pass | n/a | n/a | n/a |
| Privacy screen | n/a | Pass — "Once you've completed a reading… appears here." | n/a | n/a | n/a | n/a | n/a | Pass | n/a | Pass | n/a | n/a | n/a |
| Data deletion | n/a | n/a | n/a | n/a | **Fixed this pass** — deletion failures now surface an inline message instead of the button silently doing nothing | n/a | n/a | Pass | n/a | Pass | n/a | Pass (confirmation dialogs, genuine destructive confirmations — correct use of `.confirmationDialog`, not `.alert`) | n/a |
| Onboarding | n/a | n/a | n/a | n/a | n/a | n/a | n/a | Pass | **Fixed this pass** — step-transition cross-fades (`OnboardingFlowView`, `FirstReadingStepView`) now check `UIAccessibility.isReduceMotionEnabled` | Pass | n/a | n/a | n/a |

## App-wide / cross-cutting

- **Offline banner** — **fixed this pass**. Previously nonexistent; added `StatusBanner`
  (`Arcanora/DesignSystem/Components/StatusBanner.swift`) mounted once at `ContentView`'s
  root via `.safeAreaInset(edge: .top)`, backed by a new app-wide `NetworkStatusMonitor`
  instance (`ArcanoraApp.swift`). Also absorbs `SyncStatus` display (`.localOnly`/
  `.storageFull`/`.error`), replacing a one-shot `"Saved locally"` alert in `HomeView` that
  directly contradicted `SyncStatus.swift`'s own doc comment ("never a modal").
- **VoiceOver card labeling** — **fixed this pass**, the largest single change. `CardFaceView`
  gained `name`/`artworkDescription` parameters and now produces one combined accessibility
  element (`"{name}, reversed"` label + artwork description value) at every real call site:
  reveal sequence, reading interpretation, journal entry detail, journal timeline empty-state
  draw flow, home daily card, encyclopedia browse grid, encyclopedia related cards, card
  detail. Sibling `Text(name)` captions next to `CardFaceView` are marked
  `.accessibilityHidden(true)` to avoid double-announcement.
- **AX5 reveal scrolling** — **fixed this pass**, an explicit, previously entirely-unmet PRD
  requirement. Both `RevealSequenceView` (single card) and `RevealStepView`'s
  `MultiCardRevealView` (multi-card, HStack → VStack) now switch to a `ScrollView` when
  `dynamicTypeSize.isAccessibilitySize`.

## Known gaps carried forward (not fixed in this pass)

Tracked deliberately rather than fixed, with reasons — re-visit these before ship:

- **`.lockedFeature(featureName:valueDescription:)` is dead code.** The richer paywall
  trigger case exists but no call site constructs it; every real locked-tap in the app uses
  the more generic `.limitReached(message:)` instead. Not wrong, just underused — the
  message text is still specific per-limit, so this doesn't fail the "context about what
  was locked" acceptance criterion, but the richer case is worth using somewhere before it's
  considered dead weight.
- **The "Read" tab is still a placeholder** (`ContentView.swift`'s `PlaceholderTabView(title:
  "Read")`) — a pre-existing gap from file 05's own tab-bar wiring, not something this file's
  scope covers (per its own "doesn't invent new features for a screen that doesn't exist yet"
  note). `ReadingFlowEntryContext.spreadSelection` is fully built and tested
  (`testReadTabEntryShowsSpreadSelector`) but was, before this pass, unreachable from
  anywhere in the shipped app; Journal's new empty-state "Draw a card" action is the one
  place that now reaches it. The tab itself still needs real wiring — deferred because it
  requires deciding reset semantics for a tab-persistent `ReadingFlowViewModel`, which is a
  feature-completion question, not a states/accessibility one.
- **Several `try?`-swallowed repository calls have no failure UI** beyond the ones fixed this
  pass (draw, journal save, full/partial deletion) — e.g. `CardDetailViewModel.toggleFavourite`,
  `JournalEntryDetailViewModel`'s mood/tag/note mutations. All are local Core Data writes,
  low real-world failure probability, but per the letter of §6.10 none has an Error state.
  Not fixed here to avoid a much larger, lower-value sweep through every ViewModel in the app;
  worth a follow-up pass if local-store write failures turn out to be non-negligible in
  practice.
- **`PaywallView`'s plan-loading `ProgressView()`** — a real spinner, but not "core loop" by
  the PRD's own narrow definition (reading flow/journal/encyclopedia). Left as-is; a
  plan-card skeleton would be more consistent but isn't a spec violation.
- **Journal timeline's mood-presence dot** shows *that* a mood was logged, not *which* one,
  for sighted users scanning the list (VoiceOver gets the actual mood via
  `accessibilityLabel`). Not a color-only-meaning violation (the dot doesn't vary by mood),
  but a discoverability gap worth a product look.
- **Manual verification still needed, not just code inspection**, per the acceptance
  criteria's own wording: VoiceOver focus behavior during the reveal sequence, and real
  device Dynamic Type/Reduce Motion behavior generally. This checklist's code-level audit is
  necessary but not sufficient — run an actual VoiceOver pass before shipping any release
  that touches the reveal sequence or reading flow.

## Automated coverage

- `ArcanoraTests/AccessibilityAndStatesStructuralTests.swift` — empty-state copy phrasing
  (no "No …"/"is empty"/"nothing here" openers) and gold-never-on-`.bodyRead` contrast,
  scanned across the whole `Arcanora/` source tree on every test run.
- `ArcanoraTests/ReadingFlowViewModelTests.swift` — `drawErrorMessage` stays nil on the
  happy path; `revealContent(for:)` always carries a non-empty `artworkDescription`.
- `ArcanoraTests/JournalViewModelTests.swift` — a locked journal row refuses navigation and
  `JournalTimelineViewModel.lockedRowMessage` names the limit.
