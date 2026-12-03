# Jimmy Tweaks — Validation Record

## Mouse movement effects — December 2, 2026

- `Scripts/test.sh core`: **1,575 / 1,575** focused checks passed, including seeded trail simulation, speed activation/release, swept emission, expiration, preference repair, discontinuity handling, and the 600-particle limit.
- `Scripts/test.sh settings desktop`: passed with native desktop access. Mouse checks cover the selector and saved contextual controls, search metadata, independent click-through surfaces, negative-coordinate displays, pause/resume, screen changes, idle sampling, and shutdown. The desktop group also passed again after the final sprite brightness adjustment.
- `Scripts/build.sh Development`: passed using the configured local signing identity; helper and application signature verification passed.
- Inspected the provided Nox clip and the generated Retina dark/light preview at `build/Tests/Run.RR3OSB/desktop/mouse-effects-dark-and-light.png`. The preview places Nox Sparkles above Sparks & Smoke, with dark backgrounds on the left and light backgrounds on the right.
- Still manual: mixed-DPI physical monitor transitions, visibility through actual Space/full-screen transitions, and sustained live CPU/GPU measurements. Synthetic display geometry and overlay collection behavior are covered by native checks; these are not a substitute for those hardware/session checks.

Checks performed: October 29, 2026. Delivery packaged: October 30, 2026. All application builds and test runs were deferred until the initial implementation was in place, as requested.

## Environment

- macOS 27.0.1 on Apple silicon (`arm64`).
- Xcode 27, macOS 27.0 SDK, Apple Swift 6.4 compiler.
- Minimum deployment target: macOS 27.0.
- No Developer ID signing identity was configured on this machine.

## Completed checks

| Check | Observed result |
| --- | --- |
| Standalone Development build | Passed; native executable and local app bundle produced |
| Standalone Release build | Passed; compile-time login implementation included |
| Shared Xcode project/scheme, Release | `BUILD SUCCEEDED` with distribution signing disabled for the build check |
| Deterministic behavior suite | **2,092 / 2,092 checks passed**, including 2,000 generated opposite-anchor geometry cases |
| Native UI smoke harness | Passed for all seven Settings pages, default thresholds, 960 × 700 layout, minimum usable width, per-control search destinations, Return activation, and empty search state |
| Scripts boundary regression checks | Passed: no process, interpreter, networking, workspace-open, timer, or scheduling APIs in the scripts model/page |
| Native application configuration | Passed: macOS 27 deployment, hidden agent, single normal instance, one executable, minimal entitlements |
| Compile-time login boundary | Verified that login-service symbols are absent from Development and present in Release |
| Local signing | Ad-hoc signature and Hardened Runtime present; strict code-signature verification passed |
| Build/distribution/test scripts | Shell syntax checks passed |
| Property lists and icon | Plists passed lint; generated ICNS recognized by the OS image tool |
| Live first-run interface | Opened the app; Welcome and permission guidance appeared; Skip Setup dismissed the assistant and left Settings usable |
| Live permission status | Reported that Accessibility trust was available but input control was unavailable; affected functionality stayed blocked |
| Live search inspection | “move threshold” returned the specific moving threshold with its breadcrumb and current 5-point value |

The deterministic suite covers positive/cross-anchor dimensions, negative/fractional coordinates, Euclidean threshold boundaries, immediate/threshold ownership, subthreshold replay decisions, Command release, draining, Escape key pairing, stale resolution, suspension admission, preference repair/reset batching, search normalization/ranking, scripts syntax-only validation, retry limits, log retention boundary pruning, and serialized log appends.

The native smoke harness uses in-memory application preferences, a supplied scratch log directory, and a suspended runtime. It does not grant permissions or register a login item. The optional native AX fixture compiled successfully. Some system-service diagnostics appeared when native UI tests ran inside the restricted command environment; the harness completed successfully. A separate live UI inspection confirmed the real application opens normally.

## Checks still requiring an interactive permitted installation

These are **not claimed as passed**:

- Live system-wide resizing/moving against Finder, browsers, TextEdit, Terminal, dialogs, floating panels, constrained-size windows, and a non-AppKit app. The input-control capability was unavailable during this session, and no security grant was made by the agent.
- End-to-end inactive-app focus preservation, cursor arbitration, AX constraint reconciliation, click replay through third-party input tools, and long physical button holds during tap loss.
- Real permission grant/revocation, tap fault injection, and bounded recovery against OS-controlled failures. Pure state/geometry/retry outcomes are covered; actual system tap behavior is separate.
- Multiple physical displays and scale factors, display removal, Space changes, lock, sleep/wake, and fast user switching during an active gesture.
- Full VoiceOver operation, complete keyboard-only navigation, and additional accessibility appearance configurations.
- Five-minute idle CPU measurement, p95 gesture latency on a cooperative target, and the 500-gesture leak/reliability run.
- Actual login registration and approval with an installed Developer ID signed Release app, followed by silent sign-in startup and persistent suspension validation.
- Developer ID signing, Apple notarization, stapling, clean-account quarantined installation, and offline Gatekeeper acceptance of the actual signed distribution. The included distribution workflow is prepared but could not be executed without the owner's signing/notarization credentials.

## Delivery status

The delivered executable is a locally built, ad-hoc signed application. It is **not a notarized public release**. The source includes the full native implementation, focused tests, fixture, build scripts, distribution workflow, installation notes, and the specification. Reoccurring Scripts remains intentionally nonfunctional.

Quit any earlier test copy before opening a different copy of the local application; independently installed duplicate copies with the same local identifier are not a supported configuration. Before external distribution, set the final owned bundle identifier and complete the remaining applicable acceptance scenarios in SPEC.md.

## October 30 gesture continuation update

- Default resize corner size is now 200 logical screen points, adjustable from 8 to 400.
- Removed cancellation after repeated constrained anchor positions. A drag retains its initial target and corner outside the window and continues through size/position limits, with one bounded corrective position write per transaction.
- Returning the pointer to its starting position reapplies the original frame instead of skipping the update after an earlier resize or move.
- Development build passed. **2,172 / 2,172 focused checks** and the native UI smoke harness passed, including new checks for outside-window drags, all four corners, repeated constraints, reversal, returning to the initial pointer, and the 200-point default.
- Full physical dragging with the updated app still requires an interactive retry; these automated checks do not establish live application compatibility.

## October 30 local Accessibility hit-test fix

Xcode's paused stack identified `AXUIElementCopyElementAtPosition` on the Accessibility worker as the entry into the reported background-thread layout fault. The system-wide hit test now runs asynchronously on main and rejects our own process before worker-side attribute traversal. Foreign-window resolution and geometry writes remain on the serial worker.

The Development build and 2,172 focused checks passed. The native UI smoke harness additionally verifies main-thread hit testing when resolution starts on a background queue, rejection of our own UI, and closing/reopening Settings while the runtime remains alive. Closing Settings continues to leave the agent running; explicit Quit performs shutdown.

## October 30 review fixes

All six findings from the subsequent full code review are addressed:

- Disabling moving or resizing clears final-write cleanup after mouse-up, allowing the other enabled gesture to start. Controlled worker checks cover cancellation before and during the final write.
- Context-boundary discard removes deferred native click buffers and drains their initiating release. Checks cover an already-pending ordinary stop and a release arriving before the queued stop block. Runtime stop requests can escalate to discard.
- Own-process Accessibility hits are rejected before attribute traversal. The UI harness verifies main-thread hit testing, the local process identity, and zero attribute reads for that hit.
- Explicit log flush and shutdown drain buffered records after writer recovery, including within the automatic retry cooldown. Controlled file-failure checks verify records are written once and in order.
- Script search metadata tracks current rows after removal and reset; previously rendered row results explain removal. Table refresh preserves the selected sample.
- Preference resets clear numeric validation errors and invalid drafts even when the stored preference already equals its default. Ordinary refreshes preserve rejected drafts for correction.

Validation passed: **2,178 / 2,178 focused checks**, controlled engine regressions, native UI smoke tests, scripts boundary checks, shell syntax checks, Development and Release builds, and strict code-signature verification for both local app bundles. Test-only inspection hooks are absent from both application binaries. The engine regressions inject worker completions without installing a system event tap or granting permissions. The interactive acceptance checks listed above remain outstanding.

## Custom Shortcuts — October 31, 2026

Implemented the native module, recorder, coordinated passive/active routing, action registry and picker, independently cancellable sequences, Delay, native clipboard screen selection, and global Escape notification. The planned Scripts preview remains inert.

| Check | Result |
| --- | --- |
| Standalone Development and Release builds, macOS 27 / arm64 | Passed |
| Xcode shared scheme, Development, signing disabled for the build check | `BUILD SUCCEEDED`; isolated `build/ShortcutXcode` derived data |
| Local Development and Release bundle signatures | Strict verification passed; ad-hoc, not notarized |
| Existing focused core checks | 2,182 / 2,182 passed |
| New Custom Shortcuts checks | 171 passed: recording, matching, conflicts, persistence, execution concurrency/order, cancellation, owned-process termination, permission prompting and active/passive routing |
| Native UI smoke | Seven pages passed; populated shortcut editing, persisted Up/Down ordering, decimal Delay field, action-picker search, and existing Settings behaviors |
| Existing Window Resizer engine regressions | Passed: final-write disable and balanced deferred replay/discard |
| Existing Icon Absorber tests | 17 checks plus real helper clear-acknowledgement and service-kill/write-race checks passed; no live hiding |
| Source boundaries and diff whitespace | Passed |

No real screen selection, physical input capture/interception, security grant/revocation, or live cross-application event delivery was performed. Automated events were passed directly to the production matcher/router rather than posted globally; the owned-process cancellation test used a disposable `/bin/sleep` child. Native UI tests emitted restricted-environment macOS service diagnostics and completed successfully. Interactive checks, including drag/drop and screenshot clipboard/cancellation behavior, remain listed in [Custom Shortcuts](Docs/CustomShortcuts.md#verification).

### Add Action window fix — November 1, 2026

The action picker is now a key-capable owned utility panel, presented above Settings with explicit activation and search focus. Repeated Add Action clicks reuse the same controller/window. Cancel, Escape, the title-bar close button, and closing Settings use the same ownership cleanup; a closed picker can be reopened without retaining an unresponsive older window. Changing the selected shortcut also closes an obsolete picker.

`Scripts/test.sh` passed with regression checks for visibility/key eligibility, search focus, repeated-open identity, Cancel, title-bar close, reopening, and parent-close cleanup, in addition to the existing 2,182 core and 171 shortcut checks. The tests use native AppKit windows and isolated shortcut preferences.

### Centralized Permissions — November 1, 2026

Added the Permissions sidebar page with Accessibility, Input Monitoring, and Screen Recording entries. System Settings launch buttons, the existing access illustration, grant status labels, and the explicit Input Monitoring request now live there. Window Resizer, Icon Absorber, and Custom Shortcuts use native hyperlinks to navigate to, scroll to, and highlight the relevant entry. Capture-action permission links are supplied through action-registry metadata. Permission status polling follows the visible Permissions page, and Screen Recording uses a nonprompting preflight check.

Development, Release, and the Xcode Development builds passed, with strict verification of both local app signatures. `Scripts/test.sh` passed 2,182 focused checks, 173 shortcut/permission checks, and the eight-page UI smoke suite. The UI suite exercises all six module-to-permission links, target visibility/highlighting, searchable permission entries, and removal of permission controls from General. Repeated navigation also verifies that older highlight timers cannot clear the current target. The Icon Absorber suite passed its 17 checks and helper-client regressions with updated permission guidance. No system permission grants were changed by these checks.

### App-scoped permission reset — November 1, 2026

Added **Reset macOS Permissions and Quit…** at the top of Permissions. Confirmation requests the normal app termination path; permission polling stops, Icon Absorber releases its service, input handling stops, and owned actions receive cancellation before `/usr/bin/tccutil reset All <current bundle identifier>` runs. The command requires a validated, explicit app identity, never falls back to a system-wide reset, and has a bounded timeout. Utility failures are logged and displayed before quitting. Shortcut definitions and application preferences are preserved. This resets supported privacy decisions; it does not promise removal of every visible System Settings row or changes to Login Items.

Development, Release, and Xcode Development builds passed. `Scripts/test.sh` passed 2,182 focused checks, 185 shortcut/permission checks, and the eight-page UI smoke suite. New checks cover exact command scoping, rejection of missing/invalid identities, failure reporting, and confirmation routing. The reset executor was replaced with a fake in tests; no actual privacy permissions were reset. Both local app bundle signatures passed strict verification.

### Full review fixes — November 1, 2026

- Ordinary Quit now waits for action cancellation as well as input-engine cleanup. A disposable child of the native test harness ignores SIGTERM, and the regression confirms shutdown stays pending until the owned process's delayed SIGKILL and task cleanup finish. Cancellation remains bounded to three seconds; a failed cancellation prevents a requested permission reset.
- Icon Absorber rechecks cancellation after reading the owner's AX windows and after right-click hit testing. Injected operation boundaries verify that cancellation prevents AXPress, AXShowMenu, and mouse posting, while an already-admitted right-click pair stays balanced. No real status item is invoked by these checks.
- Recorder completion updates the shortcut that opened it, including after selection changes. Removing that shortcut discards the recording. Native UI regressions cover both outcomes.
- Return and arrow commands apply the latest pending Settings search query first. Regressions cover an edited query, first-query submission before the debounce fires, repeated arrow selection, whitespace queries, and cancelled delayed refreshes.
- The two previously unwired permission transition cases now run through `Scripts/test.sh`, adding 13 checks with injected permission probes and requests.

Validation passed: 2,182 core checks, engine regressions, 185 shortcut/permission checks, the 13 permission transition checks, Settings regressions, eight-page UI smoke, 29 Icon Absorber checks, helper client/service protocol checks, and 87 effects checks. Development, Release, and Xcode Development builds passed; both standalone app signatures passed strict verification. The effects suite ran outside the restricted sandbox to support its native fixture and Metal checks. Existing interactive acceptance gaps remain outstanding; no actual privacy reset, security grant, login registration, screenshot selection, or live icon hiding was performed.

### Icon Absorber preview invocation — November 1, 2026

Preview buttons now invoke restored original status items during a hiding compatibility pause or visibility-helper failure. They retain the existing module, suspension, session, capture, and Accessibility gates. Optional panel-position metadata no longer prevents the primary action from being routed. A separate preview status shows progress, persistent invocation errors, undetected interfaces, and reasons for disabled controls. A helper response without an active restriction no longer claims items are absorbed. Right-click respects a disabled preview button.

The new native UI regression uses the actual page/buttons/controller with injected AX operations, surfaces, permission probes, and time. It verifies click routing during compatibility pause and missing-helper failure, preservation of the hiding guard, persistent rejected-action feedback, no-interface detection, observed surface open/close, suspension for both mouse buttons, permission revocation, and removal of stale opening messages after cancellation. It never invokes a real status item or holds a visibility assertion.

The main suite passed 2,182 core checks, 13 permission transition checks, 185 shortcut checks, engine/Settings/preview regressions, and eight-page UI smoke; the separate Icon Absorber suite passed 29 checks and helper-client regressions. Development, Release, and Xcode Development builds and standalone signature verification passed. Live invocation against third-party controls remains unverified: the inspected desktop build reported Accessibility denied. The user's saved experimental hidden-AXPress option was enabled; it was not changed automatically.

### Version 1.0.0 release preparation — November 1, 2026

Built the current source with `Scripts/build.sh Release` for Apple silicon and macOS 27+. Re-ran the main suite (2,182 core, 13 permission transition, 185 shortcut checks, engine/Settings/preview regressions, and eight-page UI smoke), the 29 Icon Absorber checks and helper-client regressions, and the real Release helper's service protocol checks. All passed. The effects suite passed all 87 checks outside the sandbox after the restricted run could not start its native fixture.

Packaged the app as `Jimmy-Tweaks-1.0.0-macos-arm64.zip` with a SHA-256 checksum. ZIP integrity, strict nested code-signature verification of both the original and extracted app, and byte-for-byte comparison of the extracted executable passed. This Release build uses the existing local bundle identity and ad-hoc signing; no Developer ID identity or notarization profile is configured. It is not notarized, and the interactive acceptance gaps above remain open.

### Window resizing at screen edges and the Dock — November 1, 2026

Resize transactions now move toward the top/left before enlarging, while deferring bottom/right movement until after the size write. The previous size-first sequence could hit an app's screen/Dock constraint at the old origin even when the final anchored frame fit. Full frame readback supplies both accepted size and position; already accepted frames skip writes, and a denied position is not requested twice unless positioning changed the size. Generation checks remain before every write, including the new preparatory move.

The deterministic regression models both position and size constraints at the screen/Dock boundary. It covers all four corners, growth, shrinkage and mixed-axis changes, negative display coordinates, Escape restoration, reversal to the initial pointer, repeated accepted frames, and cancellation between writes. The original implementation failed 28 boundary/restoration assertions; the corrected implementation passed all 2,358 focused checks. `Scripts/test.sh` also passed the engine, permission, shortcut, Settings, preview, source-boundary and eight-page native UI checks. The final extra no-op/cancellation assertions were verified by rerunning the focused core suite. Development and Release builds passed, with strict nested code-signature verification. Live resizing against third-party apps and the actual Dock remains unverified; this reproduces and fixes a write-order failure, rather than establishing that no other window manager can interfere. The previously packaged ZIP has not been regenerated.

### Shared activation boundary and feature name — November 2, 2026

Renamed the interface to **Window Move & Resize**. A single **Edge Zone Size** editor in Activation Areas now defines both regions, measured inward from every edge of the outer window frame. The outer band resizes from the nearest corner; the remaining centre moves. The exact inner boundary belongs to resizing. There is no independent title-bar/content exclusion and no overlap or dead gap between the regions. When the band fills a small window, the entire frame is a resize region. Disabled gestures and unsupported windows still pass through normally. The legacy preference key preserves saved size choices and utility-reset behavior.

`Scripts/test.sh` passed 7,718 core checks, source-boundary checks, engine regressions, 13 permission checks, 185 shortcut checks, Settings/preview regressions, and all eight native UI pages. New checks cover every inner boundary and its immediate neighbours, middle-of-edge resizing, fractional and negative coordinates, small windows, outside-frame rejection, legacy saved values, range clamping, and reset. Native UI checks verify one searchable shared editor, availability with either gesture enabled, editing through to the engine preference, and reset refresh. Reviewed the generated Settings screenshot and built the Development app successfully. Live gestures against third-party windows were not exercised for this change; the existing distribution archive has not been regenerated.

### Selectable gesture effects and Furious Lightning — November 2, 2026

Added independent Visual Effects switches and Effect dropdowns to Resize Windows and Window Moving. Resize offers Iridescent Energy, Furious Lightning, and Ember Flame; moving offers Blue Mist, Aurora Veil, and Starlight Swirl. Original styles remain defaults. Selections persist independently, validate against the appropriate gesture's options, and reset with the utility. Selectors follow gesture availability, individual effects switches, the master animation switch, and Reduce Motion; resize also follows corner hints. Live style changes preserve the outgoing effect as smoke beneath the incoming style.

Furious Lightning renders angular blue-white bolts and forks along both corner arms with violet corona, changing paths and motion-dependent reach. All styles use the existing click-through, full-display Metal surfaces and smoke lifecycle. No image assets or window capture were added.

`Scripts/test.sh` passed 7,724 core checks plus source-boundary, engine, permission, shortcut, Settings, preview, and eight-page UI checks. The focused effects executable passed all 131 checks with graphics/display access: shader compilation, visible and distinct rendering for all six presets, lightning first-frame visibility and restrikes at every corner, extended branching cores, grey smoke transitions, live style changes, independent disabling, saved dropdown actions, search, reset, and Reduce Motion. Its restricted run could not access Metal or start the native display fixture; the complete run with display access passed. Reviewed generated lightning, aurora, starlight, and Settings images. Interactive dragging against third-party apps and sustained performance benchmarking were not part of these checks.

### Cartoon Wind and gentle lightning transitions — November 2, 2026

Added Cartoon Wind to the moving dropdown. Five outlined gusts start outside the trailing window edge and curl over its rim. The centre remains transparent. Direction turns smoothly with accepted movement. Wind uses the full-display drawing surface and a separate accepted-window rectangle, so exterior strokes are not clipped to the window. Its 0.38-second entrance and roughly 1.33-second departure soften visibility: release freezes emission, while existing curls drift upward, unwind, thin, and fade without becoming grey smoke.

Furious Lightning now eases in over 0.22 seconds and crossfades successive strike patterns. Release freezes the charge, breaks its cores into dimming sparks, and fades a soft grey residual. Leaving a lightning hover region requests the same fizzle without any geometry write. Suspension, permission/session loss, disabled animations, and Reduce Motion retain immediate cleanup/static behavior.

`Scripts/test.sh` passed 7,724 core checks and all existing source, engine, permission, shortcut, Settings, preview, and native UI checks. The focused graphics/display run passed 151/151 checks, including wind outside the frame and over its rim, a completely clear centre, soft entrance and departure, full transparency at completion, full-display wind rendering, lightning ramp-up and fizzle, all four corners, and hover-exit dismissal. Reviewed generated exterior-wind, departing-wisp, and lightning-fizzle images. Rebuilt the Development app. These checks use a controlled native fixture and rendered pixels; they do not claim a manual third-party-app drag session or sustained performance benchmark.

### Persistent wind field and Tesla-style electricity — November 2, 2026

Replaced the single turning wind drawing with bounded, independently moving world-space particles: diffuse grey-white ribbons, narrower curved streaks, dust, and occasional orange/yellow/red leaves. The emitter's front exceeds the window span; newly born particles follow its smoothed direction while existing particles retain their original positions and velocities. The centre mask stays clear. Release stops emission, allowing existing particles to complete their own lives, with a 2.6-second maximum departure. Previously visited display surfaces remain available for wind left behind by the moving window. Wind is bounded at 420 live particles.

Replaced the two analytic lightning arms and broad glow with irregular fractal leaders, finer branching streamers emitted from the corner/adjacent edges, and free sparks. Tight blue-white ion sheaths surround the tapered white cores. Independent charges overlap and fizzle on release. Both effects use a shared instanced Metal sprite pipeline; the original mist/energy/flame paths and static fallback remain intact. Added the particle source to the Xcode project as well as the build-script source inventory.

`Scripts/test.sh` passed all 7,724 core checks and existing source, engine, permission, shortcut, Settings, preview, and eight-page UI checks. The focused graphics/display run passed 157/157 checks, including all wind materials, an oversized wind front, unchanged old-particle paths after target relocation/vector changes, simultaneous old/new directions, bounded long-drag work, finite departure, all corner orientations, and electrical fizzle. Reviewed composited scene PNGs and generated animated GIF previews that include wind vector changes and both departures. Development build, Xcode project syntax, strict nested code-signature verification, and whitespace checks passed. These are rendered/controlled-fixture checks; manual third-party-app interaction and sustained performance benchmarking remain unclaimed.

### Messages communication-failure recovery — November 2, 2026

Investigated recorded `com.apple.MobileSMS` gestures. The November 1 log contains move/resize sequences ending normally interspersed with resize failures reporting AX cannot-complete (`-25204`). The old update path cancelled on the first failed read or setter and inherited the process-wide 50 ms messaging timeout. Apple's installed SDK headers confirm that system-wide timeout settings affect the whole client process and that per-element overrides apply only to that exact AX object. The log alone cannot establish which request failed or whether a timed-out setter had already completed.

Active frame updates now set a 100 ms per-call override on the exact target window. One cannot-complete response permits a fresh-frame reconciliation with up to 250 ms per call, within a 450 ms total budget. Each request uses at most the remaining budget; generation/cancellation is checked before reads and writes. Recovery recomputes the original absolute desired frame rather than repeating a movement delta, and restores the target's inherited timeout on every exit. Permission failures, unsupported operations, invalid elements, and exhausted recovery remain terminal. Target admission retains its existing deadline. Rate-limited retry/failure diagnostics identify read.position, read.size, write.position, or write.size without recording window titles or contents.

New deterministic regressions reproduce a 150 ms setter failing under the old allowance and succeeding through the new bounded recovery. They cover transient read/setter failures, setters that already applied before timing out, moving and all four resize corners, Escape restoration, exact retry limits, permanent errors, cancellation, total deadlines, and timeout cleanup. `Scripts/test.sh` passed these tests plus all 7,724 core checks and existing engine, permission, shortcut, Settings, preview, source-boundary, and native UI checks. The Development app rebuilt successfully and passed strict nested signature and whitespace checks.

The separate read-only probe found Messages running but did not have Accessibility permission. The native UI tool could inspect its standard window, but does not expose the modifier-drag or exact AX frame-write path needed to validate this fix. Live Messages frame mutation has therefore not been verified in this session; the fix addresses the demonstrated timeout/cancellation failure mode and provides request-level diagnostics for any remaining issue.

### Independent Tesla fingers and fourfold wind density — November 2, 2026

Replaced rapid, unrelated electrical discharges with eight persistent fingers. Each owns its random stream, lifetime, root mode, target angles/reaches, walking timer, and tip-mode timers. Pinned roots hold their edge position until collapse. Walking roots reverse chaotically and traverse perimeter corners. Each tip independently switches between slow probing and rapid sweeps; branch phases/frequencies are separate too. Leaders taper from broad white-hot bases to fine tips. Collapse retracts and dims a finger without synchronizing its neighbours, and release prevents replacements while existing fingers and sparks finish. Expanded display activation around all window edges for the new perimeter-wide roots.

Wind emission increased from 145 to 580 particles per second and its live limit from 420 to 1,680, exactly fourfold for both. Existing particle material proportions, world-space trajectory history, central transparency, and natural finite departure remain intact.

`Scripts/test.sh` passed all 7,724 core checks and the existing engine, Accessibility recovery, permission, shortcut, Settings, preview, source-boundary, and native UI checks. The focused graphics/display run passed 166/166 checks. New checks exercise twelve simulated seconds of pinned/walking roots, perimeter bounds, both tip speeds, independently timed mode changes and collapse, strong base-to-tip taper, bounded finger count, finite release, and the explicit wind rate/capacity multiplier. Wind departure tests advance its full lifetime rather than skipping directly between transition-progress values. Reviewed the updated composited scene PNGs and regenerated GIF previews; the lightning preview now includes six seconds of active hold/walk/collapse behaviour. The Development build and strict nested signature/whitespace checks passed. These checks use a controlled native fixture and rendering; they do not claim a manual third-party-app session or sustained performance benchmark.

### Resize visuals require an actual resize gesture — November 2, 2026

Resize corner markers and effects now start only after Command + right-button resizing activates. Command-only hover retains the optional cursor cue but creates no resize panel, animation timer, or renderer. After Small Drag also waits for the configured threshold. Removed the obsolete lightning-hover dismissal path. Established post-gesture idle feedback and natural dismissal remain available after an effect has actually started. Updated the Settings descriptions and current behavior documentation.

`Scripts/test.sh` passed all 7,724 core checks and existing regression/UI suites. The graphics/display feature check passed 179/179 checks, including Command-only hover suppression for all three resize presets, static-marker suppression, right-button-without-Command rejection, Immediate and After Small Drag activation, and normal dismissal. Development build, strict nested code-signature verification, and whitespace checks passed. Input admission was exercised with the controlled engine and overlay fixture; no manual third-party-app gesture session is claimed.

### Lightning channel dynamics from the Tesla-coil video reference — November 2, 2026

Reviewed the supplied 54-second local Tesla-coil video using an overview and a 10 fps motion sequence. The prior finger model rotated a mostly fixed zigzag, which produced the reported rigid-stick appearance. Replaced that geometry with independently timed restrikes: hold the proximal channel while growing a newly fractured distal route, regenerate branching crowns and secondary twigs, and briefly overlap the previous channel as an electrical afterimage. Root movement deforms the attachment region rather than rotating the entire discharge. Collapse now extinguishes the existing crooked route back toward the root. Added small radial streamers and a compact violet attachment corona, with bright white cores and fine violet streamers based on the reference.

The eight-finger pin/walk/probe/sweep behavior, Command + right-button onset, finite fizzle, and fourfold wind density remain in place. Each finger retains only current/previous bounded discharge trees.

`Scripts/test.sh` passed all 7,724 core checks and the existing source, Accessibility recovery, engine, permission, shortcut, Settings, preview, and native UI checks. The focused graphics/display suite passed 183/183 checks. New geometry checks verify that anchored proximal channels stay in place between strikes, internal segment lengths change during restrikes, branch counts/topology reform, and trees remain bounded. Regenerated the animated preview and reviewed both the composited scene PNG and a multi-frame motion contact sheet. The Development app rebuilt and passed strict nested code-signature and whitespace checks. Visual similarity remains a design judgment; these are rendered/controlled-fixture checks rather than a manual third-party-app session or sustained performance benchmark.

### Startup permission requests and automatic status checks — November 2, 2026

Removed General’s Reset All Preferences button and its search confirmation destinations. Removed Allow Input Monitoring and Check Permissions Again from Permissions. After startup initialization, the application requests missing Accessibility, Input Monitoring, and Screen Recording access once per process launch, including login launches. Already-granted access is skipped. Polling does not repeat startup requests. Native permission requests replace the former preflight-only startup path; opening System Settings remains a separate navigation action. Added guidance to enable or manually add the application if macOS does not list it. Screen Recording and Input Monitoring remain independent of core window-gesture readiness.

The existing visible-page monitoring now checks every two seconds while any permission/capability is missing and slows to 30 seconds once all are granted. Existing close/minimize/search/navigation visibility handling ends detailed polling; background eligibility and shutdown still control the remaining timer.

`Scripts/test.sh` passed 7,724 core checks, 35 permission checks, 185 shortcut checks, and all source-boundary, Accessibility recovery, engine, Settings, preview, and eight-page native UI checks. New permission tests use injected callbacks to verify missing/previously granted access, once-per-launch requests, actual timer-driven grant detection, revocation, visibility policy, optional-access independence, and termination without opening native permission dialogs. UI checks verify removed buttons/search entries, remaining Settings links, and page visibility scheduling. Reviewed General and Permissions snapshots. Development build, strict nested code-signature verification, and whitespace checks passed. Actual macOS prompt presentation and permission-list registration were not exercised; those remain controlled by macOS and require a launch of the rebuilt app.

### Visual Effects panel and continuous screen-wide effects — November 2, 2026

Added Visual Effects after Window Move & Resize in the native sidebar. Its framed Move/Resize section owns both gesture effect switches/dropdowns, Animated effects, corner hints, and the window outline. Existing preference keys and values are retained, and Settings search navigates to the new panel. Cursor and gesture controls remain in Window Move & Resize.

The separate Static frame offers No Effect (default), Snowfall, Rain, and Fireflies. A constant 220-point configuration area stays empty for No Effect and shows effect-specific amount/speed/size sliders otherwise. Each effect saves its own options. A separate application-lifetime controller creates transparent, nonactivating, click-through surfaces for connected screens. Core Animation owns the finite-lifetime particle systems; there is no application animation timer. Per-screen populations are bounded at 700 snow particles, 960 rain particles, or 175 fireflies at maximum settings. Settings closure does not stop them. No Effect, Suspend All, Reduce Motion, sleep, inactive sessions, and shutdown remove the layers/surfaces. Display changes recreate the surfaces, including screens with negative origins; waking a display cannot override an inactive user session. Window utility reset retains Static selections/options. Added both new source files to the Xcode project.

`Scripts/test.sh` passed 7,729 core checks, 35 permission checks, 185 shortcut checks, new Visual Effects regressions, and the existing source, engine/Accessibility recovery, Settings, preview, and nine-page native UI suites. New coverage verifies moved controls/search, fixed configuration height, per-effect option persistence and normalization, actual slider actions, blank No Effect state, bounded emitter models on large displays, nonactivating/click-through panels, continued operation after Settings closure, display reconnection, pause/resume, and shutdown. Display lifecycle tests use two injected screen layouts and suppress panel presentation; the restricted test environment does not expose physical displays. Reviewed the native Visual Effects screenshot. The focused graphics/display suite passed all 183 existing effect checks with the selectors relocated. The Development build, strict nested signature verification, project syntax, and whitespace checks passed. Continuous Static effects were verified through native emitter models and controlled panel lifecycle tests; sustained performance and a manual screen-wide animation session remain unverified.

### Snow Storm accumulation, erosion, and window-depth physics — November 2, 2026

Added Snow Storm to Visual Effects > Static with saved Snowfall intensity, Maximum flake size, and Wind gusts sliders. Gusts jointly increases frequency and strength; the other controls change emission and the maximum size distribution. Released snow also respects the maximum-size control. The existing fixed 220-point options area fits all three sliders and the accumulation explanation at minimum Settings width.

A deterministic bounded simulation applies gravity, drag, eased randomized gusts, swept collisions against moving window bodies, and impacts with top snow surfaces. Landed flakes merge into per-support mass/momentum fields; they are not retained as fixed particles. Conservative advection, slope relaxation, friction, edge spilling, and acceleration-driven erosion produce cohesive snowbanks with 36-point window and 12-point cursor caps. Erosion consumes bank mass and creates varied particles with world-space inertia. Swept moving-body collisions can throw airborne snow again when a window reverses into it. Window disappearance/large discontinuities release snow. Resource ceilings are 6,000 loose particles, 48 window supports, and 384 mass cells per support, with finite lifetimes, bounded spatial indexing, and explicit escaped/resource-culled mass accounting.

The application uses one 60 Hz clock only while Snow Storm is selected, with up to 120 Hz physics subdivisions and bounded catch-up. A serial metadata worker samples at most 30 times per second with one outstanding query. Only public Window Server bounds, IDs, owner IDs, levels, and order are used; there are no screenshots, window-title reads, or AX writes. Each bank has a compact, click-through, nonactivating strip ordered above its original window at that window’s level. Cursor snow is below the system cursor. Loose snow keeps its depth with foreground-window clipping. The model approximates rectangular window bodies and a 24-point cursor shelf; it does not claim arbitrary per-pixel silhouettes or a full three-dimensional snow solver. Slider changes retain the simulation. No Effect, suspension, Reduce Motion, session/sleep loss, display changes, and shutdown stop and discard all storm work. A late metadata callback cannot restart a stopped controller.

`Scripts/test.sh` passed 7,729 core checks, 43 Snow Storm checks, 35 permission checks, 185 shortcut checks, and all existing source-boundary, engine/AX, Settings, preview, and nine-page native UI suites. Storm checks cover mass transfer/conservation, inertia, both directions of moving-body impacts, height/size limits, cursor accumulation/shedding, occlusion/reordering identities, closure, slider distributions/frequency, long-running bounds, model rendering, integration clock lifecycle, and live configuration without simulation reset. The native display fixture (`bash Scripts/check-snow-storm.sh`) passed 12/12 checks, including actual Window Server ordering above the target and below an occluding window, focus-only reorder, geometry, movement shedding, input transparency, and natural top-emitted buildup. Native geometry comparisons allow the observed one-point compositor border inset rather than assuming AppKit decoration frames are identical to Window Server bounds.

Generated and visually reviewed the rendered snowbanks, cursor cap, breakup frames, native bank snapshot, and an animated fixture preview. The controlled 800×500 fixture averaged 2.857 ms per physics update across 841 updates; that excludes drawing/window-query costs and is not a sustained desktop performance benchmark. The Development app rebuilt and passed strict nested signature verification, project syntax, and whitespace checks. Manual third-party window dragging, unusual window silhouettes, and sustained multi-display performance remain unverified.

### Own-window gestures, Terminal admission, sidebar artwork, and status-item audio — November 2, 2026

Enabled native moving/resizing of Jimmy Tweaks’ ordinary titled windows. Local targets retain weak NSWindow identity and use main-thread frame changes with minimum/maximum sizing, opposite-corner anchoring, cancellation checks, and no AX self-writes. Modal windows/sheets, menus/popovers, minimized/full-screen windows, and effect surfaces remain excluded. Native point lookup respects foreground ownership and ignores mouse-transparent local overlays rather than selecting an underlying unrelated window.

Investigated Terminal’s intermittent ordinary text selection. Historical logs contain successful Terminal move/resize gestures, without a demonstrated Terminal-specific frame-update error in the inspected entries. The old admission path explicitly replays held input when its 75 ms deadline expires; that can become text selection in Terminal. A separate geometry issue made short windows’ moving centre narrow or empty under the saved 200-point edge setting. A read-only native probe found a visible Terminal window measuring 849×497 points, whose old centre was only 97 points tall. The adaptive edge inset now preserves a broader centre (about 199 points tall for that geometry), while retaining one exact edge/centre boundary and the saved requested size. Foreground admission is bounded at 180 ms, hover remains 75 ms, starting a gesture invalidates stale hover work, and foreign role/owner/parent/frame queries are batched to reduce AX round trips. New rate-limited diagnostics distinguish admission deadlines and unclaimed zones from geometry-write failures. Controlled regressions reproduce a valid 95 ms resolution staying owned instead of replaying, plus genuine timeouts and discarded late results.

General retains its 36-point sidebar row; other rows use 26 points (39 and 29 including the existing three-point spacing). Added playful, distinct code-native icons for all nine sections, with Standard, Dark, Clear, and Tinted variants including the light/dark/automatic axis. Visible Settings checks the observed macOS icon-style/custom-tint preference tokens every two seconds and redraws only on change. These tokens are read-only and undocumented; there is a safe standard-artwork fallback, and no system preference is changed. Reviewed the icon variant sheet and native General/sidebar snapshot.

Added General’s Control volume from the menu bar icon preference, default off. The local status-button overlay intercepts only wheel and middle-button input; ordinary menu clicks remain native. Physical wheel-up/down is normalized across natural scrolling, precise movement is accumulated, and momentum is ignored. Audio operations run on a serial worker and resolve the current default media output every time. Main or writable channel volume controls preserve channel balance, with clamped gains, hardware mute or per-device saved-gain mute, rollback of partial writes, and tooltip/accessibility feedback for unsupported devices and failures. Suspension, icon visibility, preference disable, and shutdown gate pending work. No microphone/system capture, global input monitor, alert-output rerouting, or extra privacy request is involved.

`Scripts/test.sh` passed 7,729 core checks, 78 display-independent desktop interaction checks, all 43 Snow Storm/35 permission/185 shortcut checks, and the existing source, engine/AX, Settings, preview, and nine-page native UI suites. `bash Scripts/check-desktop-interactions.sh` passed 101 desktop checks with a native display, plus actual sidebar geometry, toggle/search availability, and real status-item callback/worker integration using fake audio hardware. Local frame tests exercise all four anchored corners, minimum sizing, pointer-offset movement, and cancellation. The input-routing check encountered a foreign full-display surface at level 2147483646 and confirmed it was not bypassed; positive live pointer routing to the obscured fixture remains unavailable. The existing focused graphics/display suite passed 183/183 checks after the gesture changes. Development build, strict nested code-signature verification, Xcode project syntax, and whitespace checks passed.

### Snow Storm Fireplace — November 2, 2026

Added an opt-in, saved Fireplace checkbox beside Snow Storm's title, retaining the fixed 220-point configuration area and all three sliders. Staggered bricks fly from all four screen edges to assemble the hearth in under 0.8 seconds. The black firebox contains a bounded 15 Hz pixel fire and glowing tips of charred logs. A click-through, nonactivating panel sits above the Dock. Read-only Dock bounds are sampled at most every 0.75 seconds on the existing metadata worker; visible bottom and side Docks determine placement, while a hidden/unavailable Dock uses a clamped, bottom-centred 640 by 136 point fallback. The app does not change Dock preferences or contents.

Disabling breaks up the current brick poses while the shared procedural smoke renderer seeds a neutral grey puff from the hearth footprint. Smoke expands, rises, and fades fully within 1.4 seconds; a native drawing fallback covers unavailable graphics hardware. Fireplaces borrow Snow Storm's clock, with a finite, self-invalidating departure clock after selecting another Static effect. Rapid toggles bound overlapping puffs and retiring controllers. Suspension, Reduce Motion, sleep/session loss, display changes, and shutdown remove all remaining surfaces and clocks immediately.

`Scripts/test.sh` passed 7,729 core checks, 36 new Fireplace checks, 43 Snow Storm checks, 78 display-independent desktop checks, 35 permission checks, 185 shortcut checks, and all existing source, engine/AX, Settings, preview, and nine-page native UI suites. Fireplace checks cover bottom/side/negative-coordinate Dock layout, hidden-Dock fallback, bounded brick construction, evolving pixel heat, quick toggles, smoke lifecycle, click-through/nonactivation properties, saved selection, simulation preservation, and cleanup. `bash Scripts/check-fireplace.sh` passed 11/11 graphics/UI checks, including actual Metal smoke pixels, neutral colour, expansion, fully transparent completion, native checkbox action/persistence, search, and fixed-height layout. Reviewed the exported assembly, burning, and departure frames plus the options screenshot; the complete five-second animation is `build/FireplaceCheck/fireplace-preview.gif`. The read-only native lookup found no visible Dock, so live Dock sizing and input through a real covered Dock remain unverified; controlled geometry and panel-property checks cover those paths. The existing graphics suite passed 183/183 checks after the shared smoke extension. Development build, strict nested signature verification, project syntax, and whitespace checks passed.

### Snow Storm formula animation and drawing cost — November 2, 2026

Replaced the force, drag, momentum, granular relaxation, and swept body collision model with one constant-speed/sinusoidal-sway/gust update per frame. Moving window edges shift intercepted flakes to their leading X edge without changing travel rates. Each flake makes a stable 60-percent landing decision per window; skipped tops let it continue in front and settle on lower exposed tops. Quiet merged banks do no ongoing relaxation; landings blend locally, and fast movement releases a bounded fraction into formula-driven flakes. During regression work, a simultaneous-landing check caught flakes tunnelling through a bank as earlier deposits raised its surface in the same frame; the crossing check now admits those arrivals consistently.

The old renderer already used one full-screen field per display, with narrow bank strips per window. It did not allocate a full-screen field for every window. Changed individual halo-image/ellipse/state operations into batched paths, lowered presentation from 60 to 30 Hz, capped loose flakes at 3,000 and bank cells at 192, cached the narrow top-band index between geometry changes, and stopped explicitly redrawing unchanged bank shapes or reordering all banks for ordinary movement. The optional Fireplace shares the new 30 Hz storm clock; its pixel grid continues at 15 Hz.

A controlled optimized fixture with 3,000 flakes, 24 windows, a moving window, and a 2560×1440 offscreen bitmap measured the previous model at 2.721 ms/update and individual particle drawing at 29.339 ms/frame. The final implementation measured 0.242 ms/update and 6.151 ms/frame, approximately 80 percent less combined time per frame, before accounting for the lower presentation frequency. These are CPU model/raster measurements, not total desktop CPU, Window Server compositing, retina-scale, or GPU measurements. They support drawing as the dominant cost in this fixture; sustained performance on the user's full desktop remains a manual verification item. `bash Scripts/check-snow-storm-performance.sh` reproduces the current measurement.

`Scripts/test.sh` passed 7,729 core checks, 53 Snow Storm checks, all 36 Fireplace/78 desktop/35 permission/185 shortcut checks, and the existing source, engine/AX, Settings, preview, and nine-page UI suites. Updated coverage verifies constant travel without integrated acceleration, both edge-push directions without impulses, upper/lower landing variation, mass accounting, unchanged bank revisions/redraw requests, geometry-only ordering avoidance, and the 30 Hz timer. `bash Scripts/check-snow-storm.sh` passed 12/12 native checks for real Window Server stacking, focus reorder, geometry, click-through flags, natural cursor/window accumulation, breakup, bounded populations, and animation export; reviewed the updated render. Its controlled 800×500 unoptimized formula update averaged 0.525 ms across 421 steps. The optimized Release app built successfully; strict nested signature verification, project syntax, and whitespace checks passed.

### Open-bottom Fireplace, Dock clearance, and smooth irregular fire — November 2, 2026

Removed the horizontal bottom masonry. The surround starts at approximately 130% of the visible Dock length, with a minimum 40-point end allowance for small Docks and at least 16 points of clearance under the lintel where display space permits. It expands in width/depth when magnification or additional icons reach the opening's inner limits, retains the larger envelope through smaller/hidden samples, and rebuilds for a different display or Dock edge. It remains clamped to the screen, so an extreme Dock cannot be surrounded with unlimited masonry clearance. The complete fire, brick entrance, and smoke departure now use a level below the Dock, keeping icons visible in front.

Dock sampling runs at most once per 0.125 seconds on the existing worker. Window Server geometry remains the primary source. When Accessibility is already granted and the pointer is near the Dock, one app-scoped hit-element geometry query supplements backing-window bounds for magnified icons. It reads only position/size, requests no permission, enumerates no Dock items, uses 20 ms messaging timeouts, and falls back to metadata without a grant or successful read. No Dock settings or contents change. No visible system Dock was available during verification, so actual Dock magnification/hover geometry remains unverified; controlled geometry and a native Dock-level fixture cover growth and stacking.

Replaced the visible pixel cells and repeating sinusoidal fuel pattern with a smooth interpolated heat raster, continuously shaded colours, independently timed random fuel pockets, turbulent transport, charred wood/glowing cracks, and sparse embers. Fire work is bounded to 224×80 cells at 15 Hz. A controlled optimized 1820×218 offscreen hearth measured 0.103 ms for the model update and 1.706 ms for drawing per fire frame across 120 frames. This excludes Window Server/GPU composition and is not a full-desktop benchmark.

`Scripts/test.sh` passed all 7,729 core checks, 45 updated Fireplace checks, 53 Snow Storm/78 desktop/35 permission/185 shortcut checks, and existing source, engine/AX, Settings, preview, and nine-page UI suites. `bash Scripts/check-fireplace.sh` passed 15/15 graphics/UI checks, including real Window Server ordering behind a Dock-level fixture, native fixture enlargement without layer changes, smooth colour/interpolation checks, smoke, settings, and preview export. Reviewed the initial and expanded hearth renders; the updated animation includes Dock enlargement and retained surround size. The optimized Release build, strict nested signature verification, project syntax, and whitespace checks passed.

### Rain emission — November 2, 2026

The ordinary Rain and Snowfall emitters used a line shape with surface emission. Apple's documented line geometry has no two-dimensional surface, so that mode did not provide a usable line of origins. Switched precipitation to outline emission along the line. Rain's original 1.5-point source streak was scaled to less than one point at smaller settings; increased its source stroke to 2.8 points, its minimum scale to 0.55, and its tint alpha to 0.82 while retaining bounded live particle counts and click-through overlays.

The full `Scripts/test.sh` suite passed, including a new settings-to-live-layer Rain regression that checks the screen surface, line/outline pairing, positive downward drop emission, and a visibly opaque streak asset. The optimized Release build passed. Direct visual observation of Rain across the user's desktop remains unverified because a foreign full-display surface obscures the local fixture; the reproduction and regression cover emitter configuration and rendered sprite data.

The test process did not have Accessibility trust to control live Terminal windows. The Terminal read-only probe and controlled delayed-admission/short-window tests do not establish that every live Terminal interaction is fixed. Actual physical status-icon input and real-device volume writes were not performed; the native callback integration used simulated output hardware and left real volume unchanged. Live style changes in System Settings were not driven; the preference parser and rendered variants were tested directly.

### Snow Storm Christmas decorations — November 2, 2026

Added automatic decorations from local December 18 through 25. A stable selection of up to twelve visible window tops receives tiny trees, presents, snowmen, stick-figure carolers, and uneven light strands with occasional dark or flickering bulbs. Christmas Eve adds two chimneys, Santa and reindeer behind window bodies, and a periodic landing, walk, and chimney descent. The artwork uses the existing snow surface and narrow window strips, so it follows window movement and stacking without another full-screen overlay. Holiday strips redraw at six frames per second except for Santa's brief landing, and the local date is refreshed while Snow Storm runs.

`Scripts/test.sh` passed all 7,729 core checks, 53 Snow Storm checks, 16 Christmas checks, 45 Fireplace checks, 78 desktop checks, 35 permission checks, 185 shortcut checks, and the existing source, engine/AX, Settings, preview, and nine-page UI suites. Christmas checks cover local date boundaries, selection stability across focus changes, all four decoration types, chimney fallback near the screen top, click-through strips, seasonal transitions, and shutdown. Reviewed exported December 23 and Christmas Eve flight/landing/descent frames. The artwork is drawn from window geometry and uses rectangular occlusion; shaped or translucent windows can only be approximated.

### Retired Snowfall effect — November 2, 2026

Removed the separate Snowfall menu choice, its Core Animation emitter, and its unused slider keys. Snow Storm remains the only snow effect; Rain and Fireflies remain in Static. A previously saved `snowfall` effect value is normalized to `snowStorm` when preferences load. The existing Snow Storm controls retain their own values. `Scripts/test.sh` passed 7,730 core checks, all 16 Christmas checks, the updated Visual Effects UI suite, and all other suites. The native Snow Storm fixture passed 12/12 window-order, input-transparency, accumulation, and bounded-animation checks after the Christmas integration.

### Faster fireplace and visible logs — November 2, 2026

The bounded flame model and live presentation now run at up to 24 Hz instead of 15 Hz. Flame transport rises faster, while a tapered source and narrower drawing rectangle keep it in the central 68% of the opening. The log pile spans 80% of the opening with two larger, shaded, overlapping logs, curved grain, glowing cracks, and visible cut ends. The flame rectangle starts inside the pile. When Dock bounds are available, the fireplace gains enough height to expose the logs above the Dock, while its surface stays behind the Dock.

`Scripts/test.sh` passed 7,730 core checks, 48 Fireplace checks, all existing suites, and the nine-page UI smoke test. New checks cover log/flame geometry, visibility above the Dock, and the faster update cadence. Reviewed the exported burning render and native Dock preview. `bash Scripts/check-fireplace.sh` passed 15/15 graphics and layering checks. The optimized Release build, strict nested signature verification, Xcode project syntax, and whitespace checks passed. The read-only native lookup found no visible system Dock; controlled Dock geometry and native Dock-level fixtures cover the sizing and stacking paths.

### Snowbank retention during window movement — November 2, 2026

Removed the per-sample fast-window erosion rule, which could discard up to 55 percent of a bank on each moving sample. Window snow now follows ordinary dragging. When horizontal speed changes, the compact height field shifts a bounded distance opposite that change, with only mass crossing the trailing edge converted to falling flakes. A quick directional reversal after a fast, short leg releases a small additional fraction. Large geometry jumps carry the bank intact. Cursor shedding remains on its earlier small-shelf rule. The new path still visits at most 192 cells per moving support and uses no force integration or physics substeps.

`Scripts/test.sh` passed 7,730 core checks, 59 Snow Storm checks, and all existing suites. The new checks verify retention through a sustained drag, edge loss, bounded shake loss, preserved banks on relocation, and mass accounting. `bash Scripts/check-snow-storm.sh` passed 12/12 native layering, input, movement, and bounded-animation checks; its controlled 800×500 formula update averaged 0.407 ms over 421 steps. The optimized 3,000-flake, 24-window, 2560×1440 fixture measured 0.286 ms per model update and 6.146 ms for particle drawing. The optimized Release build, strict nested signature verification, Xcode project syntax, and whitespace checks passed.

### Irregular capped snowbanks — November 2, 2026

Replaced the shared flat snowbank limit with a stable, window-specific height cap per existing 8-point cell. Broad, local, and fine variations create uneven peaks and valleys; both ends taper down. Each cell stops collecting once its own cap is reached (no more than 32 points), and excess flakes continue falling. The cursor keeps its 12-point cap. Horizontal bank shifts and window resizes respect the new caps, shedding only overflow; mass accounting remains conserved. Profiles are computed when a window appears or changes width, with no per-frame profile work.

`Scripts/test.sh` passed 7,730 core checks, 62 Snow Storm checks, and all other suites. New checks cover a varied, stable per-window profile, a full bank that stops growing, and every cell staying below its cap. The native display fixture passed 12/12 layering, movement, and bounded-animation checks. Reviewed its fully saturated snowbank export to confirm the rectangular top was replaced by visible peaks and dips. Its controlled 800×500 update averaged 0.430 ms over 421 steps. The optimized 3,000-flake, 24-window, 2560×1440 fixture measured 0.306 ms per model update and 6.353 ms for particle drawing. The optimized Release build, strict nested signature verification, Xcode project syntax, and whitespace checks passed.

### Forceful maximum Snowfall intensity — November 2, 2026

Snowfall intensity now retains its gentle travel through the middle of the slider, then ramps up fall speed to four times the base rate near maximum. The high end also adds a strong prevailing crosswind and faster per-flake sway even when Wind gusts is at minimum. Gusts remains a separate burst control. Higher emission compensates for flakes leaving the screen sooner, while the 3,000-flake cap is unchanged. The travel multiplier applies to flakes already on screen as soon as settings change.

`Scripts/test.sh` passed 7,730 core checks, 66 Snow Storm checks, and all other suites. New checks compare gentle and maximum fall distance, sideways travel with zero gust strength, immediate response of existing flakes to a slider change, and high-end visible population. The native snow fixture passed 12/12 graphics, layering, accumulation, and bounded-animation checks. The optimized 3,000-flake, 24-window, 2560×1440 fixture measured 0.367 ms per model update and 6.400 ms for particle drawing. The optimized Release build, strict nested signature verification, Xcode project syntax, and whitespace checks passed.

### Static effects behind the foreground window and cursor-shaped snow — November 2, 2026

The screen-wide Snow Storm field now sits below the frontmost window on each display, refreshing its position when window order changes. Rain and Fireflies use the same relative placement and refresh it every 0.2 seconds while active. The narrow snowbank strips remain attached above their own windows. Reduced the stable, irregular window snowbank cap from 32 to 24 points. When Snow Storm starts, the visible system cursor image and hotspot are sampled once; each cursor column uses its first opaque pixel as the snow landing height, and transparent columns collect nothing. The small rectangular cursor shelf remains a fallback if no image is available. Cursor slope itself does not shed snow.

`Scripts/test.sh` passed 7,730 core checks, 73 Snow Storm checks, and all other suites with desktop access. New checks cover per-display frontmost targets, focus-order changes, lower bank caps, cursor hotspot and opaque-pixel geometry, actual landings, and transparent-column passthrough. The native display fixture passed 15/15 checks, including actual system cursor capture and Window Server stacking before and after focus changes. Reviewed the updated snowbank preview. The optimized 3,000-flake, 24-window, 2560×1440 fixture measured 0.267 ms per model update and 6.430 ms for particle drawing. The optimized Release build, strict nested signature verification, Xcode project syntax, and whitespace checks passed. Two restricted-environment test attempts hit the existing Terminal gesture timing assertion; the full suite passed with desktop access.

### No Effect menus and ordinary window-drag visuals — November 2, 2026

Replaced the separate Resize effects and Move effects checkboxes with a No Effect choice at the top of each effect menu. Previously unchecked switches migrate once to No Effect. The selected effects remain independent; the menus remain editable while animation is paused by the master switch or Reduce Motion. Added an off-by-default checkbox to apply selected effects to normal left-button title-bar moves and edge resizes. The existing event tap observes these gestures without consuming or replaying them. An asynchronous, one-in-flight Window Server metadata reader follows the original window at no more than 30 Hz; effects begin only after its measured origin or size changes. The observer performs no AX geometry writes. Mouse-up stops sampling and starts the existing visual departure. A display-sized click-through system layer is skipped during hit testing, while smaller higher-level surfaces block it.

`Scripts/check-effects.sh` passed 199/199 focused cases, including a real foreground title-bar hit and a real native window movement sample. The narrowed `Scripts/check-effects.sh --ordinary` passed 29/29 cases. These checks cover menu choices, legacy preference migration, passive title-bar and edge recognition, No Effect behavior, existing renderers, and visual dismissal. The core preference test source type-checked. The Development app build, strict nested signature verification, project syntax, and whitespace checks passed. The repository-wide test suite was not run for this scoped change.

### Independent holiday artwork and one-shot Santa — November 2, 2026

Snow Storm now has separate Decorations and Lights checkboxes in the same horizontal options row as Fireplace. Both default off and work on any date; their saved values independently control window-top artwork. The local date now controls only natural Santa visits on Christmas Eve. Double-clicking the Decorations text label posts a one-shot, in-process Santa request without toggling or saving the checkbox. That visit uses the existing chimney, sleigh, landing, and descent artwork and stops after one delivery; Christmas Eve's repeating schedule resumes afterward. A Santa-only visit adds two temporary chimney strips even when Decorations and Lights are off, then removes them when the visit ends.

`bash Scripts/check-snow-storm.sh --christmas` passed 29 focused checks covering independent checkbox settings, horizontal placement, double-click wiring, live request routing, any-date decorations and lights, Eve-only automatic visits, a manual visit outside Eve, and cleanup after its single cycle. Reviewed the Santa flight preview. The Development app built and passed strict nested signature verification, project syntax, and whitespace checks. The repository-wide test suite was not run for this scoped change.

### Visual Effects review fixes — November 3, 2026

Plain snowbanks now re-anchor above their own windows after a raise or movement, using the same click and foreground refresh paths as holiday strips. Window resizing uses the same tapered snow caps as initial construction and conserves mass when overflow is shed. Ordinary-drag feedback stops immediately when Animated effects, normal-drag effects, or the active effect is disabled. Re-enabling Fireplace starts a fresh Dock-size envelope while outgoing smoke retains its original footprint.

Fire Storm rejects hidden roof crossings and selects the first roof crossed along the ember's path. Each active burn uses a small, click-through window overlay, so the Window Server occludes flames and smoke behind covering windows. Existing burns hide when their host becomes foreground, follow its movement, and release their overlays when the smoke finishes. The existing ten-burn limit per display remains in place, with at most eight displays sampled.

Repaired the stale Snow Storm slider count and Icon Absorber test compilation inputs. The Christmas native layering checks now wait for observed Window Server order rather than force-unwrapping an immediate snapshot. Shortcut routing fixtures explicitly clear inherited physical modifiers and compare input fields before and after observation. The fireplace growth fixture scales its larger Dock beyond the saved display-width minimum.

`Scripts/test.sh` passed 7,732 core checks, all engine/AX and Settings regressions, 35 permission checks, 185 shortcut checks, 97 Snow Storm checks, 100 Christmas checks, 87 Fireplace checks, 101 desktop interaction checks, and the nine-page native UI smoke suite. Focused checks passed 211/211 gesture effects, 30/30 Crystal Frost, 39 Fire Storm cases including native fire occlusion and cleanup, 16/16 native Snow Storm cases, 28/28 Fireplace graphics/UI cases, and the rain checks. Icon Absorber selection/client checks and the real service protocol checks also passed without hiding any application. Development and Release builds, strict nested signature verification for both bundles, project syntax, and whitespace checks passed.

The optimized 3,000-flake, 24-window, 2560×1440 fixture measured 0.290 ms per model update and 6.973 ms for particle drawing, close to the review baseline of 0.270 ms and 7.133 ms. The short gesture graphics check averaged 3.310 ms per GPU batch. These are controlled fixture measurements; sustained multi-display CPU/GPU consumption and third-party window compatibility remain manual verification items.

### Decoration window-close responsiveness — November 3, 2026

Click-driven snowbank and decoration re-anchoring now shares the existing background window sampler instead of synchronously scanning the Window Server on the main thread. Only one read runs at a time; clicks during a read request one fresh follow-up. Re-anchoring uses surviving hosts from that sample, including the Santa target. Stationary strips no longer issue foreground window-order requests at 30 Hz; movement, stacking changes, new overlays, and clicks still restore their placement.

`Scripts/test.sh` passed with desktop access, including 7,732 core checks, 97 Snow Storm checks, 111 Christmas checks, all existing regression suites, and the nine-page native UI smoke suite. The focused Christmas suite also passed 111 checks with desktop access. New checks hold a background lookup open while the main run loop and snow animation continue, coalesce repeated clicks, skip a closed host, release its overlay, and discard results after shutdown. Sixty stationary decoration frames issue no window-order requests. Native fixtures verify foreground/focus layering. The Development app built, strict nested signature verification passed, and whitespace checks passed. The reported intermittent system-wide pause was not directly reproduced; these checks establish removal of the main-thread scan and repeated ordering, rather than a measured end-to-end pause reduction.

### Christmas overlay height and snow behind windows — November 4, 2026

Reproduced AppKit constraining a borderless Snow Storm panel to the menu-bar boundary: a requested frame at y=1057 was moved to y=944, and raising it another 20 points left it at y=944. StormPanel now preserves its requested desktop frame, so transparent headroom extending above the display no longer pushes lights and decorations away from their host. A native regression failed before the fix at an 80-point roof gap, then passed while moving a real window up to the menu bar and back down. Screen-edge clipping and normal menu-bar layering remain.

Added the saved, default-off **Snow only drawn behind windows** checkbox immediately left of Fireplace. Enabling it moves the snowfall field behind the rearmost sampled window and masks falling and settled snow inside all sampled window rectangles. Exposed roof snow remains visible; lights and decorations are drawn outside the snow mask. Changing the setting preserves the running simulation. Stationary banks redraw when occluding windows move. The label wraps at narrow Settings widths without squeezing Decorations or Lights.

Validation: 7,732 core checks and source boundaries passed. The native UI smoke suite passed on rerun; the first run failed in the existing positive native hit-routing fixture, while the successful rerun reported that a foreign foreground surface obscured that positive case and exercised its safe fallback. After the final layout changes, focused Settings/Visual Effects regressions, 105 Snow Storm checks, and 135 Christmas checks passed. Pixel checks cover separate and overlapping windows, exposed roof snow, negative desktop origins, and partial redraws. Native Settings previews at actual widths of 960 and 780 points were visually reviewed. The Development build and fixture compilation passed; whitespace checks passed.

### Background snowfall and window-top piles — November 4, 2026

Renamed the checkbox to **Background snowfall** and ordered the options as Background snowfall, Lights, Fireplace, Decorations. Falling snow stays behind windows while roof banks retain their rounded-corner piles. Bank masking now considers only windows ahead of the bank's host, so neither the host nor a window behind it cuts away the pile. Occlusion invalidation includes window identities and stacking order.

Validation: 7,732 core checks and source boundaries passed. With desktop access, the native UI suite passed, including Settings layout at 960 and 780 points, 107 Snow Storm checks, 135 Christmas checks, and the existing regression suites. New simulation and pixel checks confirm continued roof accumulation, rounded-corner visibility, and foreground-only bank masking. The initial restricted run stopped because a native display was unavailable. The successful desktop run reported an obscured positive pointer-routing fixture and exercised its existing safe fallback. The Development build, strict nested signature verification, and whitespace checks passed.


### V0.5 release — November 5, 2026

Set the application version to 0.5 (build 5), and derive the Developer ID distribution image filename from the built app version. The release includes the current Snow Storm segmented controls, background snowfall, overlay placement and occlusion fixes, fireplace sizing reset, and gesture-effect shutdown fixes.

Corrected the segmented-control accessibility regression to verify both the saved preference and native selection after each press. A separate native AppKit probe reproduced `accessibilityPerformPress()` returning false after successfully toggling a segment and delivering its action; its return value alone does not establish whether the action occurred.

The optimized Release build passed. All 7,732 core checks and source boundary checks passed. The built and ZIP-extracted application passed strict nested code-signature verification; ZIP integrity, SHA-256 verification, plist/project syntax, shell syntax, and whitespace checks passed. The packaged application is arm64, requires macOS 27 or later, and is ad-hoc signed without Developer ID signing or notarization.

Native desktop runs passed engine/AX recovery, 35 permission checks, 185 shortcut checks, Settings/Visual Effects and Icon Absorber preview regressions, 107 Snow Storm checks, 198 Christmas checks, and 87 Fireplace checks. The sandboxed run could not access a native display. With desktop access, two subsequent runs stopped at the existing DesktopInteractionTests assertion `native hit routing skips our mouse-transparent effect surfaces`. That file and its hit-routing implementation are unchanged in this release. The complete desktop/UI suite therefore did not pass; later desktop interaction and nine-page UI smoke checks were not reached in these release runs. Prior successful runs and desktop limitations remain documented above.


### Awake & Sleep, fresh-install cleanup, and worker upgrades — November 21, 2026

Added the Awake & Sleep Activity and J-menu submenus with the requested presets, Custom hours/minutes, indefinite keep-awake, one-session replacement, optional display assertions, remaining-time status, cancellation, and a cancellable final-thirty-second warning. Native IOKit powers the idle assertions and sleep request; shutdown sends the standard loginwindow event. The optional SMAppService root daemon has an authenticated, narrow XPC protocol, root-owned write-ahead restoration journal, five-second heartbeat / twenty-second lease, adapter-state rechecks, SIGTERM cleanup, and recovery after restart. Both build paths bundle its executable and daemon definition; distribution signs the helper before signing/notarizing the app.

Replaced the permission-only testing action with Reset Permissions and Uninstall Workers. Confirmation describes removal of settings and shortcuts. The lifecycle stops features/actions, restores power/icon state, unregisters power/login services, resets app-scoped TCC, shuts down logging permanently, removes the app preference domain and known user-data directories, and quits. Failures are reported; worker/TCC failures preserve preferences for retry. An upgrade retires older copies with the same bundle identifier before starting feature controllers, restores/quiesces the old helper, waits for unregistration before registering its replacement, and retains interrupted re-registration intent for retry. Normal upgrades preserve user settings; unconfigured helpers remain unconfigured. Existing sidebar changes were preserved.

Validation performed:

- Development and optimized Release builds passed. Both helper executables build, their launch-daemon property lists validate and match their app bundle identifiers, all Swift sources are included in the Xcode project, and helpers reject direct unprivileged execution.
- Strict app signature verification passed for both ad-hoc bundles. These are local builds, without Developer ID signing or notarization.
- All 7,732 core checks and source-boundary checks passed. Shell syntax, Xcode project plist syntax, and whitespace checks passed.
- `Scripts/check-awake-sleep.sh` passed. The compiled checker also passed with native display access. Tests cover preset/custom durations, monotonic expiry, replacement/cancellation races, real NSMenu action routing, the visible warning's Cancel button, lifecycle cancellation, display changes, helper revocation, cleanup-before-sleep and shutdown ordering, lease ownership/expiry/renewal, adapter-state reset, journaling-before-mutation, restoration retry, crash recovery, worker update/uninstall failure paths, interrupted re-registration retry, scoped data removal, stopped-log behavior, searchable Settings controls, and fresh-install confirmation routing.
- Reviewed native rendered Awake & Sleep and Permissions pages. Test operations used mock power/registration backends and an isolated fake home directory; no real sleep, shutdown, worker registration/uninstallation, privacy reset, or user-data cleanup was performed.
- The full sandboxed UI suite stops at the existing ChristmasTests requirement for a native display. The desktop-access regression run stops at the previously documented DesktopInteractionTests assertion `native hit routing skips our mouse-transparent effect surfaces`; the new feature's focused native checks pass independently. No full-suite pass is claimed.

Remaining manual acceptance: use the actual signed/notarized distribution to approve/register the daemon, verify authenticated cross-process XPC and root restoration, exercise closed-lid sessions on Apple silicon with battery/external power and adapter transitions, and deliberately exercise real sleep/shutdown, fresh-install/TCC cleanup, clean-account approval, and updating an already-installed approved helper. Apple's SMAppService SDK contract requires notarization for launch daemons; a local ad-hoc build is not proof of closed-lid deployment support. macOS may retain permission/background-item history records outside the app-owned cleanup boundary.

### Missing optional helper blocked startup — November 21, 2026

Investigated the “Couldn’t Update Jimmy Tweaks Workers” / “Operation not permitted” alert. A read-only, bundled SMAppService probe, also run outside the sandbox, reported `notFound` for the power helper. The user defaults had a legacy reinstall flag without an installation fingerprint, and there was no power-helper restoration journal. Startup incorrectly treated `notFound` as an existing worker to unregister and re-register, setting retry intent before those unauthorized operations.

Startup now leaves missing and unapproved workers untouched, deferring replacement until approval. A versioned retry flag distinguishes genuine enabled-worker updates from the old failed first-launch attempt. Legacy pending updates with an installation record migrate, and invalid first-launch retry flags are discarded. Pending recovery also takes precedence over an unchanged build fingerprint. Restoration-journal failures still stop startup. Closed-lid Settings directs users to explicit setup with a signed, notarized build.

Validation: the Development build, strict nested signature verification, source-boundary checks, and whitespace checks passed. The focused Awake & Sleep checker passed, including its native Settings rendering and confirmation routing. New lifecycle checks cover fresh `notFound`/`notRegistered`/`requiresApproval` states with the stale flag, preferences preservation, deferred approved-worker updates, genuine interrupted updates without a prior fingerprint, matching-fingerprint retries, legacy migration, and unresolved-journal protection. Tests use mock registrations and isolated preferences/home directories. Opening the rebuilt app reached its application-launch and runtime logs at 18:20:46 UTC and cleared the invalid legacy retry flag, confirming startup proceeded past worker preparation. Native window inspection failed with `cgWindowNotFound`, so visual confirmation of the live app is unavailable. No production helper registration, sleep/shutdown, privacy reset, or user-data cleanup was performed.


### Explicit permission controls and informational startup — November 21, 2026

Permission sections, guides, navigation links, and button names now use Device Control and Data Access, Input Monitoring, and Screen & System Audio Recording. Each section has a wrapping horizontal Open / Request / Check for approval row below its status. Startup only displays a once-per-launch information dialog listing unapproved permissions, including login launches; all-approved launches show no dialog. Initialization, polling, activation, and manual checks never request access. Explicit per-section requests use native APIs and then recheck observed grants. Input-control acquisition is confined to the Device Control and Data Access Request action. Missing or unavailable status is orange and granted/ready status is green.

Validation: all 7,732 core checks and source boundaries passed. The isolated native runner passed 172 permission checks plus Input Monitoring, all three permission-row interactions, Settings/search/recorder, and Visual Effects regressions. Tests cover every combination of missing startup grants, once-per-launch notices, no implicit requests, isolated/retryable explicit requests, request-without-approval, grant/revocation notifications and colors, immediate manual checks, polling, and shutdown. The strengthened layout checks measured actual window widths of 960 and 780 points and pane card widths of 640 and 460 points; full labels fit side by side at both sizes. Native UI inspection of a mock-permission preview confirmed the wrapped labels and orange status. No actual macOS permission was requested or changed during these checks.

The complete UI suite did not pass: the sandboxed attempt stopped because its Christmas fixture requires a native display; the desktop attempt reached the previously documented DesktopInteractionTests assertion, “native hit routing skips our mouse-transparent effect surfaces.” That test and its hit-routing implementation are unchanged. Later full-suite checks were not reached. Actual TCC registration/prompt behavior after denial, real approval changes, and login-launch presentation still require interactive verification with an installed app.


### Input Monitoring request skipped with effective access — November 21, 2026

Removed the listening-access guard from the explicit Input Monitoring request. The button now invokes IOHIDRequestAccess on every click, including when effective listening is already available through broader control permission. It then opens Input Monitoring settings and displays persistent request feedback with the running app path, manual + guidance, and a manual navigation fallback if the deep link fails. Added request logging without recording input. Status now distinguishes broader coverage from available input observation and never claims a separate switch is approved merely because listening succeeds. Startup notices and detailed polling treat Input Monitoring as covered when broader device control is approved. Initialization and Check for approval remain read-only.

Validation: the Development build, strict nested signature verification, source boundaries, and whitespace checks passed. The isolated native runner passed 171 permission checks and the focused Input Monitoring, permission-row, Settings/search/recorder, and Visual Effects regressions. Tests exercise both denied and successful listening checks, repeated explicit requests despite broader access, no request-return-to-approval inference, exact settings URLs, visible feedback and current app path, failed settings navigation, covered-permission startup notices, and both actual Settings widths. Native requests and settings navigation were injected in tests; no real privacy grants were changed. macOS retains control over prompt display and permission-list registration; this does not claim that repeated calls force a new system prompt.

### Version 0.5.1 — Recurring Requests and release review — November 21, 2026

Replaced the scripts preview with saved HTTP/HTTPS requests, configurable methods/headers/JSON or text bodies, Manual Only plus Run Once, optional preset/custom interval and daily local-time schedules, and real bounded response history. Requests use app-owned ephemeral sessions with no interpreter, executable downloads, request worker, or background transfer session. Suspend All, sleep, session inactivity, removal, and Quit cancel applicable work. Missed schedules are skipped. Private local storage is included in fresh-install cleanup.

Review covered the complete pending workspace, including Awake & Sleep, authenticated power-helper leases/restoration, worker upgrade/uninstall ordering, explicit permission controls, request persistence/transport/scheduling, and Settings/search integration. Fixed daily-request duplicate admission after clock rollback/history clearing; nested-editor search navigation; narrow request-table column sizing; and missing focused Icon Absorber test dependencies/obsolete permission-label expectations. The existing desktop hit-routing test compared a safe admission-time nil result against a different foreground snapshot taken later. Its expectation now uses the exact native snapshot supplied to admission, while retaining deadline and foreign-window rejection assertions. Production hit-routing behavior is unchanged; no temporary diagnostics remain.

Validation passed:

- `Scripts/test.sh`: 7,745 core checks; source boundaries; engine/AX recovery and owned-process shutdown; 171 permission checks; Awake & Sleep and closed-lid lease checks; 185 shortcut checks; HTTP request and native editor checks; Settings/Visual Effects and Icon Absorber preview regressions; 107 Snow Storm, 198 Christmas, 87 Fireplace, and 106 desktop interaction checks; and ten-page native UI smoke, search navigation, and Settings close/reopen.
- Loopback-only HTTP fixture: exact JSON/authentication payload and content type, real HTTP status/body, redirect refusal, streamed 64 KiB truncation, and cancellation. No external API endpoint was contacted.
- Request checks: private persistence/permissions, unreadable-data recovery and failed writes, interval/daily/DST scheduling, manual-only runs, overlap prevention, delayed-timer skipping, sleep/session/suspension, daily clock rollback and relaunch after history clearing, stale callbacks, and timer cancellation on shutdown.
- Native request screenshots at 960 and 780 points were inspected; headers, JSON editing, all list columns, and search scrolling to nested editors are usable. Responses remain selectable inert text.
- `Scripts/check-awake-sleep.sh`: power-session/backend races, durable lease recovery, worker update/uninstall and app-owned data cleanup, native settings, and reset confirmation with injected operations.
- Focused Icon Absorber: 29 checks, service-isolation client checks, and Python service input/boundary checks. No application was hidden.

The full suite's successful routing check observed a foreign foreground surface and exercised safe rejection; native geometry transactions remain independently covered. Actual third-party compatibility, TCC approval/prompt behavior, notarized helper installation, and closed-lid power transitions still require the manual checks documented above. No real power actions, worker registrations, privacy resets, or user-data cleanup were performed by these tests. Downloadable builds remain ad-hoc signed, not Developer ID signed or notarized.

Final artifact checks passed for version 0.5.1, build 6: Development and optimized Release builds; strict app and individual helper signature verification; no test-only hooks or fixture types in either executable; Apple-silicon architecture; ZIP integrity and SHA-256 verification; and extracted-app version, installation notes, and signatures. The release ZIP and checksum file are under `dist/0.5.1/`.

### Optional power-helper failure recovery — November 25, 2026

Separated helper availability from app-blocking startup failures. An older app that cannot be retired still blocks launch; failed power-helper preparation now leaves Settings and unrelated features available. Approval remains actionable, incompatible signatures require a compatible installation, and unexplained XPC failures/timeouts persist disablement across launches and builds until successful reset. Explicit helper session rejections remain session errors. Existing setup disablement, installation fingerprints, and pending replacement intent are preserved. Replacement fingerprints advance only after an authenticated acknowledgement.

Unresolved restoration disables power actions. An unresponsive helper can only be retired after the recovery directory is definitively absent and a bounded read-only check reports SleepDisabled=0, with a second recovery-state check after the probe. Permission errors, unreadable power state, and a newly appearing recovery marker prevent removal. Read-only monitoring can restore ordinary power actions without retrying or re-enabling the disabled helper. Reset bypasses the feature-disable gate for cleanup but retains disablement and settings if restoration or independent worker removal fails. No global power setting is guessed or cleared.

The daemon resolves its running executable through dyld, validates the expected bundle layout, and emits public startup stages/error codes with private paths/details. Its launchd keepalive policy restarts nonzero failures; terminal configuration failures exit cleanly only when recovery state is definitively absent. Unknown recovery locations retain failure restarts.

Validation passed: `Scripts/check-awake-sleep.sh`, Development build, strict app/nested-helper signature verification, source-boundary checks, project/generated-plist validation, and whitespace checks. Focused checks cover safe/unsafe retirement, permission-denied recovery paths, probe failures/races, persisted disablement across builds, approval/signature/session distinctions, previous-setting preservation, failed/successful reset, timeout/reply/error arbitration, and native degraded Settings at 960/780 points. Inspected the narrow recovery rendering; the message wraps and the disabled controls remain usable within the scroll view. Fixtures performed no real power changes, service registration/removal, privacy resets, or user-data cleanup.

The full suite did not pass. The sandboxed run passed core/feature checks and stopped because its loopback HTTP fixture could not bind. The desktop-access run passed 7,745 core checks, source boundaries, engine recovery/shutdown, 171 permission checks, and Awake & Sleep checks, then stopped at the unchanged ShortcutTests assertion “Recorder rejects ordinary typing.” That fixture constructs its ordinary CGEvent without setting explicit modifier flags. No shortcut implementation or test was changed for this task.

Production validation remains outstanding: the available keychain has an Apple Development identity, but no Developer ID Application identity. The rebuilt application is ad-hoc signed and has not been installed over Applications or registered as a production daemon. No claim is made that the currently installed daemon's original exit-code-1 cause is resolved. A signed/notarized installation must still verify authenticated daemon startup, sleep restoration, replacement, and absence of a relaunch loop.

### GitHub V0.5.2 release verification — November 25, 2026

Prepared version 0.5.2, build 7, preserving the existing local.jimmytweaks.app identity and the previous release's explicitly ad-hoc/non-notarized packaging. Includes helper recovery, named Absorbed Icons in the J menu, and visible shortcut/action table headers. The complete native UI regression binary passed with desktop/loopback access: engine/AX recovery and shutdown, 171 permission checks, Awake & Sleep and lease checks, 185 shortcut checks, exact loopback HTTP payload/status/body/truncation/cancellation, recurring requests/DST/persistence, permission and Settings regressions, Icon Absorber preview/J-menu routing, 107 Snow Storm, 198 Christmas, 87 Fireplace, 106 desktop interaction checks, and ten-page native UI smoke/navigation. The earlier ordinary-typing recorder assertion did not recur; no recorder source or fixture was modified. The latest core/boundary run passed 7,745 checks, and focused worker/recovery/degraded Settings checks passed separately.

The optimized Release build, strict app/nested-helper signature checks, ZIP integrity, and extracted-app signature/version/identity checks passed. Packaged INSTALL.txt, release notes, the app, and a separate SHA256SUMS.txt. Publishing remains explicitly ad-hoc signed and not notarized; production closed-lid daemon/hardware acceptance still requires a Developer ID signed/notarized distribution.

### Timely Helper — November 30, 2026

Development build and strict app signature verification passed. The full `Scripts/test.sh` suite passed with desktop/loopback access: 7,745 core checks, source boundaries, existing feature regressions, the new Timely Helper checks, and twelve-page native Settings smoke/navigation. The native runner now also requires its final success message, preventing an early AppKit service exit from being reported as a passing suite. Final run evidence is under `build/Tests/Run.MmyKyO/`.

Timely Helper checks cover positive hh:mm:ss validation and bounds; 80 distinct 64-point icon drawings; searchable aliases, whole-word title matching, and manual icon preservation; unnamed playback and required names for saving; saved-template round trips, updates, deletion, and corrupted-data preservation; snapshot isolation from editor changes; automatic transitions and delayed-tick coalescing; completion, skip, stop, sleep/session/suspension overlap, and manual pause preservation; J-icon countdown and hide/re-show; native title/duration editing, invalid-row rejection, icon selection, nonactivating popup contents, top-right placement, dismissal, and playback while Settings is hidden. The hide/re-show test exposed and verified a fix for menu rows being retained in their previous menu.

Rendered and inspected the editor at the minimum page width, all 80 icons, the open/search-filtered icon picker, transition card, and completion card. Added layout checks ensuring that both popup activity titles have visible width. Selected previews are in `build/Previews/TimelyHelper/`. Actual hardware sleep/wake, full-screen Spaces, multiple-display placement, and VoiceOver remain manual acceptance checks; deterministic pause tests do not put the Mac to sleep.

### Timely Helper spreadsheet editor and notification sound — November 30, 2026

Replaced the spaced editor rows with a native 26-point spreadsheet table and added per-activity Notification Sound checkboxes. Added a separate global sound picker/preview, compatible decoding of older saved rows, maximum-volume output playback, and restoration of channel volume/mute state. The Development application build completed successfully. Regression coverage was extended for these changes, but no tests were run, at the user's explicit request. The earlier Timely Helper test results above apply to the previous editor and silent notifications.

### V0.5.3 release review and validation — November 30, 2026

Prepared version 0.5.3, build 8. Review covered the application and helper lifecycle, current pending changes, script/HTTP execution and persistence, Timely Helper playback/audio, Settings integration, menu interactions, and rendering cleanup. The release includes Recurring Scripts, the separate HTTP editor, Timely Helper, notification volume selection/restoration, the compact activity menu, styled transition cards, and 42 distinct smiling encouragement companions.

Review fixes:

- Input handling now retains independent system-sleep, display-sleep, and inactive-session gates. A wake notification cannot resume an inactive session, a waking Mac cannot override sleeping displays, and session activation cannot override system sleep. These boundaries also gate shortcut admission, feedback, retries, and shutdown input cleanup.
- Icon Absorber now retains separate sleep/session gates. Wake and Space changes cannot enable preview invocation or visibility changes in an inactive session, and session activation cannot override system sleep. Native regression checks exercise both overlapping orders.
- The Recurring Scripts timer-inspection hook is restricted to TESTING builds. Verified that the optimized executable contains no ForTesting symbols.
- Corrected the standalone Fireplace fixture to exercise the current native segmented control instead of casting it to the former checkbox type.
- Corrected the native Snow Storm fixture to wait, with the original two-point tolerance, for asynchronous compositor geometry. It now explicitly exercises the production click-triggered re-anchor path when automatic timers/monitors are disabled, waits for native Z-order commits, and limits its query to its own fixture windows. The strict relative-order assertions remain in place.

Validation passed:

- `Scripts/test.sh`: 7,745 core checks; source boundaries; engine/AX recovery and owned-process shutdown; 171 permission checks; Awake & Sleep and helper leases; 185 shortcuts; Timely Helper, notification gain/restoration, editor and popup checks; actual local script execution, PATH/PWD, output, process groups, timeout and shutdown; loopback HTTP; Settings and Icon Absorber preview regressions; 107 Snow Storm, 198 Christmas, 87 Fireplace, and 114 desktop interaction checks; twelve-page native UI smoke/navigation. Final output: `build/ReleaseValidation/0.5.3/main.log`; native artifacts: `build/Tests/Run.ONTkYr/`.
- All eleven standalone scripts passed: Icon Absorber, Awake & Sleep/worker lifecycle, requests, desktop interactions, effects (211 checks), Fire Storm (39), Fireplace (28 graphics/UI checks), Rain, Snow Storm core, Snow Storm performance, and native Snow Storm (17). Results and per-suite logs are in `build/ReleaseValidation/0.5.3/`.
- Separate Crystal Frost mode passed 30 checks; snowfall/fireplace exclusion-mask checks passed; the Fireplace performance mode completed. Icon Absorber's real Release service passed clear/EOF, invalid JSON, Apple-control rejection, and input-boundary checks without hiding any application.
- Rendered and inspected all 42 distinct encouragement drawings and the notification at its actual 44-point companion size. Random selection excludes the previous character. Native pointer checks from this change set verified that hovering Skip highlights it without advancing, and one click advances exactly one activity.
- Optimized Release build; project source membership; property lists; shell syntax; whitespace; source credential-pattern scan; strict app and individual helper signatures; arm64 architecture; stable `local.jimmytweaks.app` identity; ZIP integrity; SHA-256; and extracted-app version/signature/installation-note verification passed.

The downloadable ZIP and `SHA256SUMS.txt` are in `dist/0.5.3/`. The app remains explicitly ad-hoc signed, not Developer ID signed or notarized. Real hardware sleep/closed-lid behavior, signed daemon approval/replacement, full-screen/multiple-display notification placement, and VoiceOver remain manual acceptance checks. The native pointer-routing fixture observed a foreign foreground surface and exercised safe rejection; owned-window frame transactions are covered independently. Tests did not grant permissions, register workers, change real output volume, perform real power actions, or remove user data.

### Test audit and targeted execution — November 30, 2026

Consolidated the native launchers into one selectable runner; Settings smoke no longer invokes every feature. `Scripts/test.sh` now requires groups (or explicit `all`); aliases route to the same group, selections are deduplicated, and shared compiler setup caches unchanged binaries. Removed assertion-free Terminal diagnostics and repeated slider-containment assertions. Replaced coarse geometry sampling with exact boundary/corner/interior probes and a smaller seeded sample: core checks decreased from 7,745 to 1,553. Distinct failure/recovery, permissions, audio restoration, lifecycle, and graphics coverage was retained. GPU/layering/performance checks remain opt-in. Audit details and the group map are in `Tests/README.md`.

Scoped validation: core (1,553 checks), source boundaries, runner help/invalid-input/deduplication behavior, shell syntax, and Swift fixture parsing passed. Timely and Settings passed through the shared runner. Consolidated Awake & Sleep/worker/degraded-settings, desktop (114 checks plus native callback checks), and fireplace (87 checks plus moved Settings controls) passed. Moving async worker checks into the runner exposed a main-run-loop issue; the runner now pumps async work while keeping subsequent AppKit checks on the synchronous main thread. No full regression or GPU/performance run was repeated after the audit.

### Timely inline schedule and completion estimates — November 30, 2026

The J menu expands inline with a darker rounded inset, left-hand disclosure arrow, grey past activities, current/upcoming durations and projected clock times, and a completion estimate. Clicking the header or the current expanded activity contracts the schedule without advancing it; Skip remains separate. Long schedules scroll. Settings shows the active schedule’s completion, or the selected valid draft’s finish if started now; paused estimates explicitly assume resume now. Paused menu projections refresh only while the dropdown is open.

After the test audit, only `Scripts/test.sh timely` was run for the final UI update; it passed, including native dropdown resizing without dismissal, current-row collapse, bounded long schedules, projection stability, pause/resume, skip/completion, and Settings completion text. Final artifacts: `build/Tests/Run.20Wly3/timely/`. Inspected the native expanded-dropdown and full editor renders, copied to `build/Previews/TimelyHelper/`. Shell syntax and whitespace checks passed. No full-suite, GPU, performance, packaging, or installation run was performed for this UI update.

Timely schedule display refinement: retained the small grey duration beneath the title, moved the projected clock time into a separate right-aligned grey field, formatted clocks as h:mm AM/PM without seconds or prefixes, and removed the inset outline. Only `Scripts/test.sh timely` was run; it passed. Native renders: `/Users/james/Code/JimmyTweaks/build/Tests/Run.NklCYK/timely/`, with refreshed previews in `build/Previews/TimelyHelper/`.


### Timely notification snooze and finish time — November 30, 2026

Added popup-only Snooze controls with 1m, 5m (default), and 10m choices, plus the whole schedule’s projected completion time. Snoozing holds the finished activity and preserves the continuation’s elapsed progress, shifting only the active run. Completion cards can also be snoozed. Saved templates and the Settings editor remain unchanged.

`Scripts/test.sh timely` passed with desktop access. Checks cover each duration, repeated snoozes, exact completion shifts, sleep/manual pause, Skip/Stop/restart, completion-card snoozing, delayed-tick coalescing, stale popup actions, unchanged saved bytes, and unchanged Settings draft/duration controls. Native transition and completion renders were inspected in `build/Tests/Run.iuISBC/timely/` and copied to `build/Previews/TimelyHelper/`. Whitespace checks passed. No full-suite, packaging, or installation run was performed for this change.

### Xcode local launch repair — December 1, 2026

The installed 0.5.3 (8) app aborted before AppDelegate startup. The December 1
crash reports identify `DYLD`, `Library missing`, and a library-validation
rejection of `JimmyTweaks.debug.dylib` because the loading executable and library
have no acceptable matching Team ID. Both were signed with the self-signed
Jimmy Tweaks Local Development certificate; strict signature verification alone
passed and did not detect this runtime restriction. The bundle was arm64, its
executable and plist paths were correct, its minimum OS was compatible, and no
quarantine attribute was present. The local app is not Developer ID signed or
notarized and Gatekeeper assessment rejects it; this repair does not change
distribution signing or Gatekeeper policy.

Set `ENABLE_DEBUG_DYLIB = NO` in both Xcode target configurations, keeping
Hardened Runtime and the existing certificate. The executable now contains the
application code directly. README and LocalDevelopment document the fix, the
preview-support tradeoff, and Build/Run/install behavior. No app runtime,
preferences, privacy approvals, helpers, or installer logic were edited.

Build and bundle checks: clean Development and Release Xcode builds passed in
`build/LaunchFix-Xcode`; no debug/preview dylibs are generated, and the
Development executable has no debug-dylib load dependency. The existing local
updater's verifier accepted both products and their two helpers. Project plist,
source boundaries (`Scripts/test.sh boundaries`), and whitespace checks passed.
Build logs: `build/launch-fix-xcode.log` and `build/launch-fix-release.log`.

Installation and launch checks: compiled the existing LocalUpdater and used it
to install the verified Xcode Development product to `/Applications/Jimmy
Tweaks.app` without a permission reset. It reported successful replacement and
launch. NSRunningApplication confirmed that exact installed path, completed
launch, and accessory activation policy. The application log recorded a
deliberate launch and running window gestures. Reopening the installed path
made Jimmy Tweaks the foreground application with its 960×998 Settings window
onscreen; it remained running on subsequent checks, with no new crash report.
Installed strict/deep signature verification passed. Evidence:
`build/launch-fix-install.log` and `build/launch-fix-running.log`.

The app intentionally has no Dock icon; its J status item is preference
controlled, and deliberate launches/reopens show Settings. Xcode's only shell
build phases build the two helpers. There is no post-build or scheme install
action: Build does not install, Run launches the build product, and
`Scripts/update-local.sh` builds, installs, and reopens the Applications copy.


### Timely activity drag-and-drop and context menu — December 1, 2026

Removed the activity reorder arrows, retained the compact removal button, and added local row dragging with animated neighboring rows, a floating row preview, and an accent insertion line. Draft order changes only on a valid drop. Right-click during dragging, Escape, dropping outside the visible table, losing key-window status, or detaching the page cancels. Idle row context menus offer Duplicate and Delete; duplication preserves all activity properties with a fresh UUID immediately below the original. Editor changes remain independent of active playback and saved schedules.

`TEST_ROOT="$PWD/build/ActivityEditorTests" bash Scripts/test.sh timely` passed. Added native AppKit checks cover preview isolation and rendering, moves in both directions, return-to-origin, right-click/Escape/outside cancellation through the pointer tracking loop, ordinary click-to-edit, context targeting, duplicate identity/properties, deleting the last activity, and edge scrolling of long schedules. Input checks invoke the table's event tracking directly, following the existing native harness rather than depending on application activation. Native artifacts: `/Users/james/Code/JimmyTweaks/build/ActivityEditorTests/Run.sjZzYP/timely/`; inspected the drag render. `bash Scripts/build.sh Development` and strict app/helper signature verification passed. No full-suite, packaging, or installation run was performed for this change.

### Menu bar volume event routing — December 1, 2026

Reproduced scroll and middle-button events reaching the system menu bar host without reaching the application's transparent status-button overlay. The existing tests invoked overlay callbacks directly and missed this routing failure. Replaced the overlay with local and global mouse-only event monitors that share one handler and check the native button's current screen bounds. Left/right clicks retain native handling. Disabling, suspending, hiding the icon, and shutdown remove both monitors and clear pending input state. Audio device access and serialized writes are unchanged.

`Scripts/test.sh desktop` passed with native display access, including local monitor delivery, external-event screen coordinates, off-icon rejection, paired middle clicks, feedback, and observer lifecycle. Source boundary checks and `git diff --check` passed. A separate temporary native status-item fixture received one mute callback and one volume callback from actual system-routed mouse events with no overlay. That fixture restored the pointer and used print-only callbacks; neither it nor the regression suite changed real audio settings. The sandbox-only desktop run could not complete because macOS display services were unavailable; the native-access run completed successfully. The installed application was not replaced or restarted.


### Animated menu bar volume display — December 1, 2026

Successful J-icon scroll and middle-click actions now show the volume percentage or `(Mute)` beside the J, smoothly resizing the native status item over 180 ms. Each result restarts a two-second timeout; expiry restores the latest Timely countdown or square icon. Common-mode timers keep feedback working during native menu tracking. Reduce Motion resizes immediately. Disabling controls, suspension, hiding, and shutdown cancel feedback and animation, and stale queued results cannot revive it. Audio failures keep their existing tooltip/accessibility reporting.

The native desktop suite passed with fixture-only audio, including repeated-adjustment timeout resets, expiry during menu tracking, countdown restoration and animated replacement, interrupted-collapse reversal, Reduce Motion, unavailable-volume fallback, failures, and lifecycle cancellation. Inspected native percentage, mute, and normal icon captures in `build/Tests/Run.riLe4B/desktop/`; final desktop artifacts are in `build/Tests/Run.VoD1mq/desktop/`. The Timely suite passed; an existing native dropdown expansion assertion failed once during the final combined run and passed on a standalone `Scripts/test.sh timely` rerun. The sandbox-only attempt could not access native menu bar services; native-access runs compiled and exercised the AppKit status item. `git diff --check` passed. No real output volume was changed, and the installed application was not replaced or restarted.

### Mishmash and native monitor audio — December 2, 2026

Added Mishmash directly below General, with a distinct native slider icon. Moved menu-bar scroll-volume and middle-click mute controls there without changing the existing stored preference. Added a separate opt-in native DDC monitor-volume switch, automatic unique output-name matching against each external service's EDID, checksummed VCP 0x62 reads/writes, reported-maximum scaling, saved-volume mute, physical-identity checks, and cancellation on output/configuration changes. The serial worker combines adjacent same-direction pending scroll requests while preserving mute/direction ordering. Native controls retain precedence; Timely notification audio retains its existing backend. Bundled the MonitorControl MIT notice in command-line and Xcode builds.

The Development application build passed with disposable ad-hoc signing. Desktop and Settings suites passed with native display access, including fake-hardware DDC protocol/scaling/mute/error tests, slow-read coalescing and cancellation tests, Mishmash controls/search/sidebar placement, all 13 Settings pages, and existing status feedback. Inspected `build/Tests/Run.qmCNh8/desktop/mishmash-and-sidebar.png`. The combined run subsequently encountered the previously recorded Timely native dropdown growth assertion; standalone `Scripts/test.sh timely` passed in `build/Tests/Run.dOmfM9/`. Sandbox-only native checks cannot provide the required desktop/CoreAudio services. Source boundary checks, Xcode project plist validation, and `git diff --check` passed.

A temporary read-only native diagnostic matched the current CoreAudio output, LG HDR 4K, directly to its DDC service and read volume 8/100. Initial ancestor-based registry discovery failed on this machine; the final implementation reads identification from the DDC service's own EDID and does not infer associations from registry traversal order. No real volume/mute changes were made. Physical volume adjustment, mute, sleep/wake, and reconnection remain live acceptance checks. The installed application was not replaced or restarted; the disposable built app is `build/Development/Jimmy Tweaks.app`.

## December 2, 2026 — Bed time nag

- Added one-night bedtime reminders independent of Timely schedule playback, with immediate activation, a configurable repeat interval and morning cutoff, persisted snooze/deadline state, and sound using the shared Timely selection and volume.
- `Scripts/test.sh timely settings boundaries` passed with desktop access. The final popup keyboard/contrast changes and activity-fixture scroll adjustment were verified with another passing `Scripts/test.sh timely` run.
- Bedtime regressions cover evening/early-morning cutoffs, historical DST gaps/repeated hours, cutoff edits, restart and expiration, coalesced availability recovery, stale callbacks, all snoozes, schedule popup priority, shared audio selection/cancellation, Settings controls, and keyboard snoozing without initial focus theft.
- Validated 128 unique messages (32 with source attribution), independent shuffle bags, and 16 distinct transparent 1536 × 1024 illustrations. Inspected the artwork sheet, native popup, and top-of-page Settings rendering.
- Disposable ad hoc app build passed deep/strict code-signature verification, with all 16 bundled artwork files matching the source assets. Project plist validation and `git diff --check` passed.
- Native tests require desktop access; sandboxed AppKit cannot enumerate displays. The configured local signing identity likewise requires access outside the sandbox.
- Final normal signed Development build passed using `Jimmy Tweaks Local Development` with an isolated build root at `build/BedtimeNagSigned`. Xcode project source/resource membership was also checked for all four new Swift files and the artwork folder.

## December 2, 2026 — One-minute snooze and deployment

- Bedtime's main button now says **One more minute!** and snoozes for one minute. The integrated dropdown includes **1m**, **5m**, **10m**, **30m**, and **1h**; the controller accepts every listed duration.
- Native Timely tests and the normal signed build passed from a fixed source snapshot, avoiding concurrent checkout edits during compilation.
- Deployed with `LocalUpdater`: terminated the previous running instance, replaced `/Applications/Jimmy Tweaks.app`, and launched that exact installed path. Preferences and privacy approvals were preserved.
- Recorded the user's standing meaning of “deploy” in `AGENTS.md` for future chats in this repository.


## 2026-12-02 — JTweakz rebrand and overflowing potion artwork

Renamed the Xcode project, target, shared scheme, app products, entitlements
filename, current documentation, and user-facing app copy to JTweakz. The
AppKit wordmark draws a true horizontally mirrored final Z while searchable
text, accessibility names, and filenames use ordinary JTweakz. Added an ink,
violet, potion green, and warm cream lab theme, sidebar lockup, General welcome
panel, and matching About treatment. The code-native flask icon is filled to
the neck with pale bubbling froth spilling over the rim and dripping outside;
the mirrored Z now sits entirely against green for contrast. Exported PNG and
ICNS artwork matches the signed build resources byte for byte.

Preserved the existing bundle ID, executable, reusable certificate, log paths,
preferences, and window/menu autosave keys. The new updater source path is
JTweakz.app; the installed destination remains the existing Jimmy Tweaks.app
under AGENTS.md. No installation, launch, or privacy reset was performed.

Validation: 1,581 core checks and source boundaries passed. All 20 local updater
checks and script checks passed. Native Settings regressions and the 13-page
UI smoke passed with desktop access, including search, permissions, menu
editing, and close/reopen behavior. Inspected the rendered General and About
screens. The signed Development build passed app and helper signature checks;
its designated requirement matches the existing installed app. Xcode lists the
JTweakz target and scheme; every project file reference resolves. Plist, shell
syntax, and whitespace checks passed. The initial sandboxed Settings attempt
could not complete through desktop services; rerunning with desktop access
passed. Build: build/Development/JTweakz.app. Render artifacts:
build/Tests/Run.g43GMX/settings/.
