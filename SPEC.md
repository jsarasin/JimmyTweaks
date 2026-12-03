# JTweakz — Implementation Specification

Version: 1.0  
Specification date: October 29, 2026  
Minimum operating system: macOS 27.0  
Deliverable: a native Swift/AppKit utility; this document contains requirements, not application implementation.

## 1. Authority and product contract

JTweakz is a hidden, single-process macOS agent that provides system-wide window resizing and moving, with one native Settings window. **Recurring HTTP** sends configurable HTTP/API calls manually or on optional schedules. **Recurring Scripts** runs configured local executables with shell arguments, PWD, output destinations, and optional schedules.

This specification consolidates the current request and the finalized decisions retrievable from the referenced “macOS Window Resizing Utility” conversation. The retrieved conversation ends with the confirmed architectural choices and independent configurable moving threshold. The current request supplies the remaining binding scope. Details not expressly fixed by those sources are resolved here, especially in §16; they are implementation decisions, not claims about inaccessible earlier messages.

**MUST** indicates an acceptance requirement. **SHOULD** indicates an implementation preference whose deviation needs a documented reason. Requirements apply to the initial deliverable unless explicitly described as a platform constraint.

The implementation MUST deliver:

- Swift, pure AppKit, programmatic Auto Layout, one application bundle, one executable, and one application process per logged-in user session.
- A monolithic codebase with concrete internal responsibilities and no extensibility framework.
- Background operation after Settings closes; reopening the application opens the existing Settings window or creates it if necessary.
- Prominent Status, persistent master suspension, individual utility preferences, immediate settings application, and both application-wide and per-utility preference resets.
- A first-run, guided, skippable permission assistant that can be reopened later.
- Command + right-button corner resizing, with Immediate activation by default and an adjustable threshold alternative.
- Command + left-button interior moving, enabled by default, with its own adjustable 5-point threshold.
- Plain-text normal logging retained for seven days, local UserDefaults preferences, optional Release-only launch at login, and direct Developer ID distribution with notarization.
- Functional HTTP/API requests with configurable methods, headers, bodies, optional schedules, Run Once, and bounded response history. No interpreter or executable script downloads.

No other functional utilities are part of this version. There is no menu-bar status item and no global shortcut for opening Settings. Runtime operation requires no account, network connection, analytics, or telemetry.

## 2. Platform and application structure

### 2.1 Technology

Use Swift and the stable Xcode toolchain supporting the macOS 27 SDK. Set the deployment target to 27.0. Support Apple silicon; additional architectures are required only if macOS 27 and the selected toolchain officially support them and they are included in the tested distribution. Do not claim support for untested architectures or earlier operating systems.

Use AppKit for every user interface, including Settings, permission guidance, tables, dialogs, overlays, and feedback. Do not use SwiftUI, embedded web interfaces, or cross-platform interface frameworks. Prefer system controls, system fonts, semantic colors, and SF Symbols where available.

The app runs as the current user, with `LSUIElement = YES`, outside App Sandbox, using Hardened Runtime. It MUST NOT require administrator privileges, install a privileged component, or start a separate application-owned background executable.

Use public frameworks: AppKit/Foundation, ApplicationServices Accessibility APIs, Core Graphics event services, and ServiceManagement for the login preference. Public OS services do not change the single application-process requirement. No private window-management APIs are permitted.

### 2.2 Concrete internal responsibilities

These are ordinary concrete types/files within the application target, not independently deployable components. Do not create a generic utility framework merely to represent these responsibilities.

| Responsibility | Owns |
| --- | --- |
| Application coordinator | Startup, reopen, one Settings window, explicit quit, lifecycle shutdown |
| Preference store | Typed defaults, validation, schema migration, change delivery, resets |
| Runtime coordinator | Effective enablement, suspension, utility health, bounded recovery |
| Permission coordinator | Read-only trust/capability checks, startup information, explicit requests, automatic monitoring |
| Window gesture controller | One event tap, gesture state, event ownership, physical-button tracking |
| Accessibility window controller | Hit testing, target validation, frame reads/writes, geometry reconciliation |
| Feedback controller | Optional cursor and nonactivating overlay lifetime |
| Settings controllers | Split view, navigation table, page content, native search results |
| Search metadata catalog | Stable control identifiers, descriptive metadata, destinations |
| File logger | Serialized append, rotation, retention, opening current log |
| Recurring requests | Persistent request definitions, pure schedule calculations, app-owned transport, bounded real history |

AppKit mutations MUST run on the main thread. Event interception MUST run on its own run-loop thread. Cross-process Accessibility work MUST run on a separate serial worker; it MUST NOT block the event callback or main thread. Logging uses a serial background writer. Share immutable preference/runtime snapshots with the event thread, and serialize gesture transitions on that thread.

Each gesture and each activation of the window engine has a generation identifier. Results arriving after cancellation, suspension, target replacement, or engine shutdown MUST be discarded. Recheck that identifier and the admission/termination gate before every AX write, including corrective writes; finishing an already-started call never authorizes the next call in its transaction. Escape restoration gets a distinct, bounded restoration generation that is also invalidated by suspension, permission loss, or target destruction. Only one geometry write transaction may be in flight; coalesce pending pointer positions to the newest value.

## 3. Lifecycle, activation, and suspension

### 3.1 Launch and reopen behavior

| Entry condition | Required result |
| --- | --- |
| First deliberate application open | Show Settings on Status and present the permission assistant as a sheet |
| Later deliberate open while process is absent | Start eligible background features; show Settings on Status |
| Reopen while already running | Bring the single existing Settings window forward, retaining its current page; create it on Status if closed |
| Launch at login | Honor saved suspension and utility preferences; show no Settings or assistant; request missing system permissions once |
| First-ever startup happens at login | Request missing system permissions; defer Settings guidance until deliberate open |
| Close Settings or its final window | Keep the agent running, even if every utility is disabled or suspended |
| Quit JTweakz | Finish shutdown and terminate the application process |

Use Launch Services/AppKit reopen handling and the public open-application launch-event information to distinguish login startup from deliberate open. In particular, inspect the login-item information in `kAEOpenApplication`/`keyAEPropData`; do not infer login startup from whether a window happens to be visible. See [Apple’s launch-event constants](https://developer.apple.com/documentation/coreservices/apple_events/1556410-launch_apple_event_constants).

Opening multiple copies of the same installed app MUST route normal open requests to the existing instance. Do not add a hand-built cross-process control service. Document duplicate independently installed bundles as unsupported; distribution validation covers normal reopening of the same installed bundle.

Provide an explicit **Quit JTweakz** action in the persistent Settings footer and a standard application Quit command while Settings is active. Closing a window MUST NOT imply quit. Quitting does not unregister a previously enabled login item; the login preference explains this.

### 3.2 Persistent Suspend All

An always-visible native toggle labeled **Suspend All** belongs to Settings window chrome, outside the page scroll area and search results. It MUST remain reachable on every page, during search, and when another page has an error. Its value persists across closing Settings, quitting, and subsequent launches, including login startup.

When enabled:

1. Persist the new value and close the gesture admission gate immediately.
2. End any active manipulation at the last accepted frame; do not roll it back.
3. Resolve a pending unclaimed gesture using §9, remove feedback, and stop admitting new operations.
4. Drain an already-owned physical button sequence safely, then remove the event tap when no owned sequence remains. Ordinary input is never disabled.
5. Preserve every per-utility and per-gesture preference.

One Accessibility request already executing may complete within its configured timeout. No subsequent frame transaction may start. Status must not imply that an in-flight external request can be recalled.

When suspension is turned off, automatically start eligible enabled features. Missing permission and exhausted failure states remain visible. Turning suspension off MUST NOT erase a Failed state or create an unlimited retry loop; use **Retry** for an exhausted failure.

Settings navigation, preference editing, permission guidance, log access, resets, and request configuration remain available while suspended.

### 3.3 Utility state and recovery

Represent configured intent separately from effective runtime state. A saved enabled preference is never changed merely because permission is missing or a start attempt fails.

Window Move & Resize has one utility enable preference and separate Resize Windows and Move Windows switches. The event engine runs if the utility is enabled, at least one gesture is enabled, suspension is off, the user session is active, permissions are sufficient, and engine health permits it.

| Effective state | Meaning and action |
| --- | --- |
| Disabled | Utility preference off, or both gestures off; show the precise reason |
| Suspended | Suspend All is on; preserve intent and show any underlying permission/failure detail |
| Paused — Session Inactive | Screen locked, session switched away, or system asleep; resume automatically after revalidation |
| Permission Required | A required capability is unavailable; offer guidance, no repeated prompting |
| Starting | Engine startup or bounded recovery is in progress |
| Running | Event engine operational; gesture-specific availability also shown |
| Failed | Engine retries exhausted; expose reason, last failure time, Retry, and Open Log File |
| Request state | Manual, Scheduled, Running, Paused, Disabled, or Needs setup; separate from input-engine health |

For app-owned engine faults, allow one initial attempt and up to three retries after 1, 2, and 4 seconds. Cap recoveries at three within any rolling 60-second interval, including event-tap disablement recovery. After exhaustion mark Failed and stop. A successful uninterrupted 60 seconds clears the burst counter. A deliberate Retry, or disabling then enabling the utility, begins a new user-requested attempt cycle.

Permission denial, unsupported target windows, and target-app-specific Accessibility failures are not engine failures. Do not retry a denied permission automatically. An event tap disabled because the user or system has removed access must transition to Permission Required or Paused, as appropriate, rather than fighting the system. Recheck eligibility before every retry. HTTP requests have no automatic application-level retry mechanism.

## 4. Settings interface

### 4.1 Window and navigation

Create exactly one resizable Settings `NSWindow`, initially approximately 960 × 700 points, minimum 780 × 560 points. Save the window frame using standard AppKit frame autosaving; repair a saved frame that lies entirely off the current displays. Support standard keyboard navigation, resizing, scrolling, light/dark appearance, increased contrast, and Reduce Motion.

The root content controller MUST be `NSSplitViewController`. The left sidebar MUST use a view-based `NSTableView` with native selection and group rows. The detail pane uses concrete AppKit view controllers and programmatic Auto Layout. Tables for search results, request rows, and run history MUST also be native `NSTableView` instances. See [NSSplitViewController](https://developer.apple.com/documentation/appkit/nssplitviewcontroller) and [NSTableView](https://developer.apple.com/documentation/appkit/nstableview).

Sidebar order:

1. **General**.
2. **Mishmash**.
3. **Permissions**.
4. **Logging**.
5. **About**.

A divider separates these settings from activities:

6. **Window Move & Resize**.
7. **Visual Effects**.
8. **Icon Absorber**.
9. **Custom Shortcuts**.
10. **Recurring HTTP**.
11. **Recurring Scripts**.
12. **Awake & Sleep**.
13. **Timely Helper**.

Keep a search field visible at the top of the sidebar, Suspend All visible above the split content, and Quit JTweakz in a persistent footer. Status and suspension state must be understandable without opening a disclosure group. A suspended-state banner also offers **Resume All**, which changes the same master preference.

All valid preferences apply immediately; there is no global Apply or Save button. HTTP and script definition editors use explicit Save actions. Numeric field editing commits on Return, focus exit, or a paired stepper action. Invalid text stays visible with an inline error and does not change the saved value. Disabling a parent control preserves its child values and shows why those controls are unavailable. Turning a feature off ends its active gesture as in §9; other edits are snapshotted for the next gesture.

### 4.2 Prominent Status page

Display, in this order:

- A large overall state summary and the current Suspend All state.
- This explanatory copy: **“JTweakz runs in the background. Closing Settings does not stop enabled features. To change settings, open JTweakz again from Applications.”**
- Window Move & Resize state, configured utility switch, individual resizing/moving states, and any blocking permission or failure.
- Recurring HTTP with its own enable switch, runtime status, and optional schedules.
- Permission summary with **Open Permission Assistant** and **Review Permissions** actions.
- Failed-feature recovery actions, when applicable.
- **Open Log File** and links to the applicable Settings pages.

A fully running utility can still have one gesture disabled. Show “Running — resizing only” or “Running — moving only” as appropriate. If both are disabled, show “Disabled — both gestures off.” Request status is independent of the window input engine.

### 4.3 Other pages

| Page | Required content |
| --- | --- |
| Window Move & Resize | Utility switch; shared Activation Areas section; Resize Windows section; Window Moving section; cursor preference; gesture explanations; current capability state; Reset Window Move & Resize |
| Recurring HTTP | Enable switch; saved requests; HTTP editor; optional schedule; Run Once; real history and response inspector; reset |
| Recurring Scripts | Enable switch; saved executables; separate script editor; shell arguments/PWD; optional schedule/timeout; internal or appended output; run history; reset |
| General | Menu bar icon, suspension, Release-only Launch at Login preference; background/reopen explanation |
| Mishmash | Menu-bar scroll volume and middle-click mute; optional native DDC monitor volume fallback |
| Visual Effects | Framed Move/Resize and Static sections; gesture effect switches, styles, hints, outline, and animation; persistent screen-wide effect selector with fixed-height configuration area |
| Permissions | Current permission/capability states; why each is needed; Open System Settings; automatic status checks; app-scoped fresh-install reset with worker removal |
| Logging | Fixed Normal logging and seven-day retention explanation; current file path; Open Log File; Reveal Logs Folder; I/O error state |
| About | JTweakz name, app version/build, minimum supported macOS, concise feature description, configured-request networking statement |

Do not add runtime modes or environment management to these pages. General is the home for the single compile-time-gated login preference, not a build-management interface.

## 5. Searchable per-control metadata

### 5.1 Catalog contract

Every user-facing preference and actionable control MUST have metadata, including page links, transient assistant buttons, search controls, reset actions, request fields, and persistent chrome actions. Read-only status groups and table destinations also need entries so users can discover their explanations.

Each entry contains:

| Field | Requirement |
| --- | --- |
| Stable ID | Unique, nonlocalized identifier, independent of the visible label |
| Label | Localized visible control or destination name |
| Description | Plain-language explanation of effect and limits |
| Keywords | Synonyms, abbreviations, alternative spellings, gesture terms |
| Destination | Page ID, section ID, and control/focus ID; presentation action for transient UI |
| Breadcrumb | For example, Window Move & Resize › Window Moving › Drag Threshold |
| Availability | Enabled/disabled/conditional, with explanation; dynamically evaluated |
| Value summary | Safe human-readable current value where meaningful |

Stable IDs may share a destination when multiple discoverability terms describe one control. User-entered script content, arbitrary URL values, window titles, and logs MUST NOT be incorporated into the global Settings index. Catalog request controls using generic labels; local request selection is separate from global Settings search.

### 5.2 Matching and result behavior

- Use `NSSearchField`, with a 100 ms debounce; target updated results within 150 ms after the debounce for the entire local catalog.
- Trim leading/trailing whitespace; normalize case and diacritics. An empty/whitespace query restores normal detail content and the preceding page/scroll position.
- Split nonempty queries on whitespace. Every token must match at least one metadata field in an entry; tokens may match different fields. Match substrings; do not add fuzzy matching or remote search.
- Rank exact label matches first, label prefixes second, remaining label matches third, descriptions fourth, and keywords/breadcrumbs fifth; resolve ties by sidebar order, section order, then label. Use the weakest matching token to determine a multi-token entry's tier.
- Present results in a native table in the detail pane, keeping the sidebar, search field, Status navigation, and Suspend All visible. Each row shows label, breadcrumb, a concise description, and unavailable state when relevant.
- Up/Down selects results while search is focused. Return opens the selected result; if none is selected, select and open the first result. Clicking a result does the same. Tab can move into the results table.
- Opening a result clears the query, navigates to its page, expands the destination section, scrolls the control into view, gives it keyboard focus when appropriate, and highlights it for about 1.5 seconds. Use a static outline when Reduce Motion is enabled.
- Navigation never activates the destination action or changes a preference. Searching “reset” must never reset anything. Searching for assistant controls opens the assistant and focuses the appropriate step/control without requesting permission automatically.
- For a disabled control, focus its containing group/help if the control cannot accept focus; show the disabling reason. Keep disabled preferences searchable. Controls absent from the compiled app, including the unavailable login preference, are absent from the index.
- Escape while searching clears the search and restores the previous page; it never changes suspension.

With zero results show **“No settings found for ‘{query}’.”**, followed by **“Try a feature name, gesture, or permission.”** and **Clear Search**. Escape and Clear Search return to the previous page. Announce the result count and empty state to VoiceOver without moving focus on every keystroke.

### 5.3 Minimum metadata inventory

The following IDs define the minimum catalog; §10 and §13 give their full behavior. Add entries for any further controls introduced in implementation.

| ID or ID family | Destination / representative keywords |
| --- | --- |
| `global.search`, `global.search.clear` | Search / find, filter, no results |
| `global.suspendAll`, `global.resumeAll`, `global.quit` | Persistent controls / pause, stop, resume, exit |
| `navigation.{pageID}` | Every selectable sidebar destination |
| `status.background`, `status.windowState`, `status.scriptsState` | Status / hidden, running, failed, requests |
| `status.retryWindowEngine`, `status.openAssistant`, `status.reviewPermissions`, `status.openLog` | Status actions |
| `window.enabled`, `window.resize.enabled`, `window.resize.activation`, `window.resize.threshold` | Resizing / Command, cmd, right click, corner, immediate, small drag |
| `window.edgeZoneSize` | Shared activation areas / edge, corner size, boundary, resize, move, centre, points |
| `window.move.enabled`, `window.move.threshold` | Moving / Command, left drag, interior, five points |
| `window.resize.effectsEnabled`, `window.resize.effect`, `window.move.effectsEnabled`, `window.move.effect` | Independent visual effects / animation, style, lightning, energy, flame, mist, aurora, starlight |
| `window.feedback.cursor`, `window.feedback.cornerHints`, `window.feedback.frame`, `window.reset` | Feedback / pointer, overlay, outline, reset |
| `general.launchAtLogin` | General / startup, sign in |
| `permissions.{capability}`, `permissions.{capability}.open`, `permissions.reset` | Permissions / access, trust, monitoring, setup |
| `assistant.{stepID}.{actionID}` | Appropriate assistant step / back, next, skip, grant, check, finish |
| `logging.status`, `logging.retention`, `logging.path`, `logging.open`, `logging.reveal` | Logging / normal, seven days, plain text, logfile |
| `scripts.enabled`, `.list`, `.add`, `.duplicate`, `.remove`, `.name`, `.url`, `.method`, `.schedule`, `.run`, `.history`, `.clearHistory`, `.reset` | Requests / recurring, reoccurring, HTTP, API, manual, schedule, response |
| `scripts.request.{UUID}` | Generic request-selection destination; no user content in the index |
| `reset.{scope}.confirm`, `reset.{scope}.cancel` | Corresponding reset dialog; discover through its parent reset destination without confirming |
| `about.version`, `about.platform` | About / version, build, macOS |

Use `reoccurring` in the utility's visible name exactly as requested and index both “reoccurring” and “recurring.” Buttons duplicated across pages may have distinct control IDs but MUST bind to the same underlying action/preference.

### Sidebar icons and status-item audio

General keeps a 36-point row; all other Settings sidebar entries use 26 points, plus the table’s three-point spacing. Each entry uses distinct, playful code-native artwork. Render Standard, Dark, Clear light/dark, and Tinted light/dark variants with monochrome tinted motifs and readable translucent clear backgrounds. Read the observed `AppleIconAppearanceTheme`, `AppleIconAppearanceTintColor`, and custom tint value without changing system settings. These preference tokens are not a public AppKit styling contract: unknown/missing values fall back safely. Respect the style’s Light/Dark/Automatic axis. Recheck every two seconds only while Settings is visible and not minimized; regenerate rows only on a style/color change.

Mishmash has Control volume from the menu bar icon, off by default and available when the icon is shown. When enabled and not suspended, physical wheel-up raises and wheel-down lowers the current default media output in four-percent steps; accumulate fine trackpad movement and ignore momentum. Middle-button release toggles mute. Ordinary menu clicks and other buttons pass through. Observe scroll and middle-button events locally and through a mouse-only global event monitor for system-hosted menu bar items. Act only over the native status button’s current screen bounds; remove both monitors when disabled, suspended, hidden, or shut down. No keyboard monitoring or additional privacy grant is needed. Resolve the default Core Audio output for every operation, preferring main controls and otherwise adjusting writable output channels while preserving their balance. Bound volume to zero through one. Use hardware mute when available, otherwise preserve/restores per-device gains for software mute. Report unsupported fixed-volume devices and failures in the tooltip and accessibility announcement. Use a serial worker; roll back already-written channels if a transaction fails. Queued actions must check enable/suspension/shutdown gates. Never alter the separate alert-sound output route.

Mishmash also has **Control monitor volume with DDC**, off by default. Preserve the existing `general.menuBarAudio` stored preference when moving the scroll/middle-click control; its searchable destination is now `mishmash.menuBarAudio`. Persist the separate DDC preference as `mishmash.monitorAudio`. Prefer CoreAudio when writable gain controls exist. Otherwise, when DDC is enabled, match the current audio output name to exactly one external DDC service's EDID product name, ignoring case, whitespace, and punctuation while retaining digits. Reject missing or ambiguous matches. Resolve services afresh, verify their EDID and registry identity before each operation, and validate the current/default output before writing. Use speaker-volume VCP `0x62`; require a valid checksummed initial reading and positive reported maximum, and never guess a level when reading fails. Mute by saving volume and writing zero; restore only for the same physical display/output, and discard saved state if external controls changed the volume. The feature must work without MonitorControl or an external executable. Combine adjacent same-direction pending scroll inputs on the serial worker; preserve mute and direction-change ordering, and cancel stale work on output/configuration changes, suspension, hiding, or shutdown. Timely Helper notification audio keeps its existing backend.

After successful scroll/middle-click audio operations, temporarily replace the status title with the rounded volume percentage or `(Mute)` (`(Unmuted)` if volume is unavailable). Keep the flask artwork. Smoothly resize the native status item over 180 ms in each direction, honoring Reduce Motion with immediate resizing. Restart a two-second common-mode timeout on each result; afterward restore the latest Timely countdown or the square flask icon. Countdown/menu refreshes must not overwrite feedback or restart its animation. New feedback can reverse an active collapse. Disable, suspension, hide, and shutdown cancel feedback and animation timers; pending results from an earlier enabled session must not revive feedback. Failures retain tooltip/accessibility reporting without starting feedback. Changes outside the flask controls do not trigger the display.

### Visual Effects panel

Visual Effects is a separate Settings destination immediately after Window Move & Resize. Move/Resize contains the resize/move effect dropdowns, each starting with No Effect, plus Animated effects, Show Corner Hints, Show Window Outline, and an opt-in Show effects for normal window drags checkbox. Migrate a previously unchecked resize/move effect switch to that gesture's No Effect selection, then retire the switch key. The gesture panel retains activation, thresholds, enable switches, cursor behavior, and per-window reset. Keep the dropdowns editable while Animated effects or Reduce Motion temporarily prevents animation.

With normal window drag effects enabled, observe unmodified left-button title-bar drags and edge resizes through the existing input tap without suppressing, replaying, or rewriting those mouse events. Read public Window Server bounds and order on a serial worker, with one metadata sample in flight and at most 30 samples per second while dragging. The first visible, eligible window under mouse-down remains the target. Show the selected move effect only after its origin changes, or the selected resize effect only after its size changes from an initial edge press. Do not trigger effects from ordinary content clicks, higher-level system surfaces, or frame changes without a matching active drag. Preserve the window's native movement and sizing; the observer performs no AX frame writes. Mouse-up stops observation and starts the existing effect departure. Turn this observer off by default; No Effect for both menus creates no passive observation work.

Static provides a top-level effect dropdown (No Effect by default, Rain, Fireflies, Snow Storm) and a configuration region with a constant 220-point height, empty for No Effect. Selected effects expose their own saved controls. These effects continue across attached screens when Settings closes, with transparent, nonactivating overlays that ignore mouse events and are hidden from accessibility navigation. Put each full-screen Static effect field below the frontmost ordinary window on its display, updating the order when that window changes; window snowbank strips remain attached to their own windows. Suspend All, Reduce Motion, sleep, inactive sessions, and quit remove the overlays and particle work. Screen changes rebuild surfaces for the new display layout. No Effect creates no continuing overlays or animation work after any finite Fireplace departure finishes. Static effects do not require window gesture or screenshot permissions. Bound particle lifetimes and populations. Rain and Fireflies use Core Animation without an application animation timer; Snow Storm uses its own bounded 30 Hz formula/drawing clock only while selected. Previously saved Snowfall selections resolve to Snow Storm. Reset Window Move & Resize retains Static settings.

#### Snow Storm

Snow Storm is a long-running Static effect. Its three sliders are Snowfall intensity, Maximum flake size, and Wind gusts (coupled strength and frequency), with independently saved values. Emit a size distribution from the top of each attached display. Through the middle of Snowfall intensity's range, retain the existing gentle travel. Toward maximum, increase vertical travel to roughly four times the base rate and raise emission enough to offset shorter on-screen lifetimes. Apply the intensity multiplier to existing flakes immediately when the slider changes. Snowfall intensity must not alter horizontal gust timing, strength, or per-flake sway. Wind gusts alone controls horizontal bursts, upwind-edge snow emission, and occasional circular vortices near a display edge. Keep gust randomness independent of the flake-emission sequence. Update loose flakes once per frame with fixed travel formulas; there are no integrated forces, gravity/drag solver, impulses, full-body swept collisions, granular momentum, or physics subdivisions.

Blend landed mass into a small height field per window or cursor support. Each window cell has a stable, window-specific cap formed from broad, local, and fine variations, with lower limits at the edges and no height over 24 logical points. Excess flakes continue falling once a cell and its neighbours are full. Cursor snow remains capped at 12 points. Spread new deposits over adjacent bins; leave stationary banks unchanged between landings. Window snow stays attached through ordinary dragging. A bounded lateral shift opposite a change in window speed moves only the existing height-field cells; mass that crosses the trailing edge becomes falling flakes. A quick directional reversal after a fast, short leg releases a small additional fraction of the bank. Do not remove a fraction on every fast movement sample. Treat a large geometry jump as relocation with its bank intact, rather than a shake. Cursor movement retains its existing speed-based shedding rule; sharp silhouette angles do not shed snow. Resize, closure, and overflow preserve mass accounting.

A moving window's leading edge shifts intercepted falling snow's X coordinate to that edge, without changing its travel rate or adding a bounce. Briefly exempt freshly shed snow so it can stay behind the moving window. Each flake has a stable, independent 60-percent landing decision for each window: the remainder travels in front of that window and can land on a lower exposed top. Stationary window bodies do not block falling snow. Index only narrow top bands, rebuilding the index when window geometry changes; check the cursor silhouette directly.

Read on-screen window bounds, owner, ID, level, and front-to-back order through public Window Server metadata on a serial worker, at most once per 30 Hz tick with one read in flight. Read cursor position without installing input capture. Sample the visible system cursor image and hotspot once when Snow Storm starts; find each column's topmost opaque pixel and use that Y as its landing surface, leaving transparent columns empty. Fall back to the approximate cursor shelf if no image is available. No window titles, contents, screenshots, or AX writes are needed. Each accumulation strip is nonactivating and click-through, ordered above its original window at that window's level so foreground windows occlude it. Reordering without movement updates stacking, while geometry-only changes do not reorder every bank. Detached snow retains foreground-window occlusion masks. The cursor's strip sits below the system cursor. Use rectangular window frames.

Limit the model to 3,000 loose flakes, 48 windows, and 192 drift cells per support. Draw all loose snow into one full-screen surface per display, batching dots and large-flake arms into paths by depth and entrance opacity. Snowbanks use compact strips, with explicit redraw requests only when their shape or size changes. Render at 30 frames per second with bounded elapsed time and no catch-up subdivisions. Settings changes preserve the active model; switching away, suspension, Reduce Motion, sleep/session loss, display changes, and shutdown discard snow/overlays and stop the clock. Late window-query results cannot recreate a stopped effect.

Place independent Decorations and Lights checkboxes horizontally beside Fireplace in the Snow Storm options row, both off by default. Decorations places a stable mix of miniature trees, presents, snowmen, and stick-figure carolers on up to twelve eligible window tops; Lights independently adds unevenly sagging green wire and old-style incandescent glass bulbs below the top edge of those windows, with occasional dark and briefly flickering bulbs. The checkboxes work on any date and keep artwork on each window's existing accumulation strip, preserving window movement, stacking, input transparency, and snow behavior. Christmas Eve alone starts repeating Santa visits naturally, even if both artwork checkboxes are off. Santa adds up to two chimneys, preferring roofs with open sky, flies behind windows with reindeer, lands near a chimney, walks over, and descends. Double-clicking only the Decorations text label starts one complete Santa visit on demand on any date without changing the Decorations checkbox or saving a new preference. After that visit ends, non-Eve skies return to their checkbox-controlled state; Christmas Eve resumes its automatic cycle. Use the existing full-screen snow surface and bounded strips without adding full-screen layers. Check the local date periodically only to start or stop natural Santa visits. Limit idle artwork redraws to six frames per second, with faster updates for the brief landing sequence.

#### Snow Storm Fireplace

Place a saved Fireplace checkbox beside the Snow Storm title within the fixed options area; default it off and hide it for other effects without losing the choice. Enabling sends staggered, rotating bricks from all four screen edges into a hearth in under 0.8 seconds. The masonry has two side walls and a lintel, with no bricks across the bottom. When Dock geometry is visible, leave enough height above it for the logs and fire while the fireplace remains behind the Dock. Draw a black firebox and a centred pile of large charred logs with glowing cracks spanning about 80% of the opening. Smooth, irregular flames rise from inside that pile, occupy a narrower central span, and release sparse embers. A bounded heat field (at most 224 by 80 cells) evolves and presents at up to 24 Hz using independently timed stochastic fuel pockets and turbulent transport. Interpolate its continuously coloured raster, with no visible pixel cells or repeating sinusoidal source bands.

Sample visible Dock geometry at most every 0.125 seconds on the existing metadata worker. Start at about 130% of the current Dock's length, with a minimum 40-point end allowance for small Docks, and leave at least 16 points of clearance below the lintel where screen space permits. Expand when magnification or extra icons reach the opening's inner limits; retain the larger envelope through smaller/hidden samples until disabled. Reposition/rebuild for a different screen or Dock edge, clamp to the display, and orient side-Dock artwork inward. Before any visible Dock geometry is available, use a bottom-centred 640 by 136 logical point fallback, clamped for small screens.

Use on-screen Dock-owner bounds and level, without titles, screenshots, or system preference changes. When an existing Accessibility grant permits it and the pointer is near the Dock, supplement those bounds with one targeted hit element's position/size for magnified icons; use a short timeout, no enumeration, no permission prompt, and retain metadata-only operation without a grant. Present the entire fire/brick/smoke overlay one level below the Dock and above ordinary windows. The Dock remains visible in front, while the nonactivating overlay ignores input and has no accessibility navigation entry.

Disabling makes the current brick poses break apart and fade into an expanding grey puff through the existing procedural smoke renderer, with a native drawing fallback. Finish the departure within 1.4 seconds. Keep at most two puffs per controller and two retiring controllers during rapid effect switching. Active fireplaces borrow Snow Storm's clock; selecting another effect detaches only the finite departure onto a self-invalidating clock. Suspension, Reduce Motion, sleep/session loss, display changes, and shutdown remove all artwork and clocks immediately. Slider changes preserve the running fire and snow simulation.

## 6. Permission assistant and monitoring

### 6.1 Permission policy

Accessibility trust is required for cross-application frame manipulation and the active filtering event tap. Never request permissions during startup or status checks. On every process launch, including login launches, show one information dialog listing the unapproved permission panels, with an OK button; omit it when all needed access is covered. Input Monitoring is omitted when broader Device Control and Data Access already covers listening. Request missing access only from the corresponding explicit Request button using the native permission APIs. Skip existing grants for Accessibility and screen capture and permit explicit retries. Input Monitoring requests always invoke IOHIDRequestAccess, including when the native listening check already succeeds through broader access. Request input-posting access only from the Device Control and Data Access Request action once Accessibility trust is available. macOS controls approval and whether a previously denied request displays a prompt; users may need to enable the app in System Settings.

Use a modifying session event tap rather than a passive global monitor because gesture ownership requires suppressing selected mouse events. Apple's documented security distinction assigns modifying event taps to Accessibility authorization and passive listening to Input Monitoring. **Do not blindly require both permissions.** See [Advances in macOS Security](https://developer.apple.com/videos/play/wwdc2019/701/).

Input Monitoring supports Transparent shortcuts and the global recorder; it is not an additional prerequisite for the window capture path. Already-granted Accessibility may also permit observation. A failed tap alone is insufficient evidence that Input Monitoring is missing: distinguish trust, session availability, tap creation errors, and OS policy using documented capability checks. Do not fabricate a definitive diagnosis.

Screen Recording supports Icon Absorber’s optional original menu-bar icon pictures; denial retains application-icon fallback and does not block window gestures. Requesting permission does not capture an image. No Accessibility permission is requested for HTTP requests, Apple Events automation of other apps, filesystem-wide access, or notifications. Receiving the application's own launch event is not automation of another application.

Use OS-visible permission category names appropriate to the supported version/localization. “Accessibility” in this document names the API capability; explanatory copy must not rely on one permanently fixed System Settings label or pane URL. System Settings deep links are best effort; always provide a textual Privacy & Security navigation fallback. Permission grants remain user actions in System Settings.

### 6.2 Permissions pane

Use the System Settings panel names for the three sections: **Device Control and Data Access**, **Input Monitoring**, and **Screen & System Audio Recording**. Keep internal permission identifiers stable and retain older terminology as search keywords.

Each section displays its live status above a horizontal row of **Open [panel name]**, **Request [panel name]**, and **Check for approval**. Wrap button labels so all three fit at the current default and minimum window widths. Open navigates to System Settings without requesting access. Request calls only that section's native permission API and rechecks the observed grant; a request result alone is not approval. Check for approval immediately checks and updates status without requesting access. Granted/ready status is green; missing access is orange. If Device Control and Data Access is approved but input control is unavailable, show an orange explanation with Request/restart guidance.

Input Monitoring is an optional alternative for listening without broader device control. Its Request action always invokes the native API and then opens Input Monitoring settings, with visible guidance and the current app path if no prompt appears or the app is missing from the list. Native listening checks do not prove a separate Input Monitoring switch is approved; show “Covered by Device Control and Data Access” for broader access, otherwise report available input observation or missing access.

The launch information dialog lists only uncovered permissions; input-control readiness is a separate capability, not a fourth approval. Dismissing the dialog leaves Settings and available background features usable. No grant is stored as a preference. When a grant becomes available, automatically activate eligible enabled features unless suspended or in an exhausted Failed state. If macOS requires a restart, explain the manual quit/reopen route.

### 6.3 Rechecks and revocation

Recheck on application activation, return from System Settings, session resume, and relevant tap/Accessibility errors. Poll every two seconds while Permissions is visible and any permission/capability is missing, slowing to 30 seconds once all are granted. Closing/minimizing Settings, searching, or navigating away ends detailed polling. In the background, check every 30 seconds while the input engine is eligible and ready, or every two seconds while core access is missing. There is no background permission timer while all functional utilities are disabled or suspended; recheck before resume. Each permission section also provides a read-only Check for approval button for an immediate refresh.

On revocation, close the admission gate, end any current operation at the last frame, clear feedback, drain event ownership where possible, and display Permission Required. Do not display repeated alerts or repeatedly reopen System Settings. System-enforced tap shutdown may prevent perfect draining; the cleanup constraints in §9 apply.

## 7. Window eligibility and hit testing

### 7.1 Target selection

The target is the topmost eligible visible window **under the initial mouse-down point**, whether active or inactive. Do not substitute the frontmost application's window, a window behind an unrelated surface, or another window when the pointer leaves the target during dragging.

Use `AXUIElementCopyElementAtPosition` and its owning-window relationship or a bounded parent walk, then validate the owning process and frame. Perform the initial system-wide hit test asynchronously on the main thread because a hit on our own process can synchronously invoke AppKit layout. Resolve ordinary JTweakz windows through native NSWindow geometry on main, without AX self-writes. Resolve foreign elements and apply their frame writes on the serial Accessibility worker. Batch role/parent/window and frame-related Accessibility reads to reduce cross-process calls. Bound ancestor traversal to 32 elements and detect cycles. Use the actual accessible window or independent sheet/panel element whose position and size are being changed, not an arbitrary child control. Cache hover results briefly, invalidate on relevant window/process/display changes, and revalidate at admission.

The scope includes standard windows, dialogs, sheets, and floating panels wherever public Accessibility attributes permit the requested operation. Eligibility is based on capabilities, not a standard-window-only whitelist:

- Frame attributes are readable and finite, with positive width and height.
- Resizing requires settable size **and position**, because all four corners must preserve their opposite corner.
- Moving requires settable position and a readable size.
- The element is visible, not minimized, not closing, and belongs to an available user application.
- Skip native full-screen windows, system-protected surfaces, menus, tooltips, popovers without an independently manipulable window, and elements whose target identity cannot be established safely.
- JTweakz’ ordinary titled windows support the same gestures, with native minimum/maximum sizing and anchored corners. Modal alerts, sheets, popovers, menus, full-screen windows, and effect surfaces remain excluded.

Do not activate, focus, raise, or reorder the target. Do not use `AXRaise`, set focus/main-window attributes, or activate the owning application. Some apps may themselves activate in response to their own geometry changes; record this as an app compatibility limitation, not a reason to issue a compensating focus change.

There are no foreign-application-specific exclusions or adapters. Unsupported windows pass through normally. A target's inability to resize does not prevent moving if moving requirements are satisfied.

### 7.2 Shared edge and centre regions

All measurements are logical screen points. One shared **Edge Zone Size** setting defaults to **200 points**, adjustable from **8 to 400 points** in whole-point increments. Measure it inward from every edge of the window's outer Accessibility frame. The outer band, including its inner boundary, resizes; the remaining centre moves. A point belongs to exactly one region, with no gap or overlap. Cursor points on the outer frame boundary remain eligible within a 0.5-point numerical tolerance.

Within the outer band, choose the closest geometric corner: top-left, top-right, bottom-left, or bottom-right. Ties resolve in that order. Lock that corner when the gesture is admitted. The band includes the middle of every edge. On shorter windows, automatically limit the band to preserve a usable moving centre. Let `s` be the shorter side and preserve `min(s / 2, max(96, min(200, s * 0.4)))` points of centre along that side; the effective inset is the smaller of the requested edge size and half the remaining side. One effective inset still serves both gestures, with no gaps or overlaps.

Moving uses the same edge-size boundary, with no additional title-bar or content inset. Command + left-drag in the centre intentionally takes precedence over a control's ordinary drag after activation. A plain click retains ordinary behavior subject to §9.

Right clicks outside the resize band and left clicks outside the moving centre pass through. Disabling either gesture does not change the shared boundary or assign its region to the other gesture. Unsupported windows retain normal input behavior.

### 7.3 Input modifiers and buttons

The shortcuts are fixed: Command + physical/logical right-button events for resizing and Command + left-button events for moving. Either Command key qualifies. Trackpad secondary clicks qualify when macOS emits right-button events. Control-click does not substitute for right-click. Extra buttons do not qualify.

Command must be held at the initial down. Pressing Command after a button is already down MUST NOT capture that sequence. Additional Shift, Option, or Control modifiers at the initial down make the sequence ineligible; Caps Lock does not. Extra modifiers pressed during an active operation end it at the current frame. No aspect-ratio modifier or alternate shortcut is included.

## 8. Gesture geometry

### 8.1 Coordinates and timing

Use one normalized global coordinate system: logical points, origin at the primary display's top-left, positive x to the right and positive y downward. Pointer and Accessibility geometry MUST be normalized into this space before calculations. AppKit overlay conversion must account for its different origin convention. A single-desktop bounding-box flip is insufficient unless validated for the display arrangement.

Do not multiply drag thresholds by backing scale or divide already-point-based Accessibility values by it. Support fractional coordinates, negative display origins, different display scales, stacked displays, and a change in which display contains the cursor. Use `Double` precision for calculation and a 0.5-point equality tolerance. Round only where an API requires it.

Threshold activation uses Euclidean straight-line displacement from mouse-down, not accumulated path length: `distance = sqrt(dx² + dy²)`. Activate when distance is **greater than or equal to** the configured threshold. Once active, do not deactivate because the pointer moves back below it.

The first active geometry update includes the full displacement since mouse-down. The threshold is a dead zone for activation, not a permanent offset subtracted from motion. This can produce a first update of approximately the threshold distance; it does not recenter the window beneath the pointer.

### 8.2 Window resizing

Immediate mode claims an eligible Command + right-button down as soon as target validation succeeds, with no movement threshold. The first down alone need not change geometry. Dragging applies live resize updates. A click/release with no motion is consumed and does not show a context menu.

In **After Small Drag** mode, use an independent default threshold of **5 points**, adjustable from **1 to 30 points**, step 1. Preserve the stored threshold while Immediate is selected; disable its editor with an explanation that Immediate does not use it.

Capture the initial frame `(x0, y0, w0, h0)`, pointer `(p0x, p0y)`, selected corner, and opposite anchor. Let pointer displacement be `(dx, dy)`. Desired geometry before constraints is:

| Dragged corner | Opposite anchor | Desired width | Desired height | Desired origin |
| --- | --- | --- | --- | --- |
| Top-left | `(x0+w0, y0+h0)` | `w0-dx` | `h0-dy` | `(anchor.x-width, anchor.y-height)` |
| Top-right | `(x0, y0+h0)` | `w0+dx` | `h0-dy` | `(anchor.x, anchor.y-height)` |
| Bottom-left | `(x0+w0, y0)` | `w0-dx` | `h0+dy` | `(anchor.x-width, anchor.y)` |
| Bottom-right | `(x0, y0)` | `w0+dx` | `h0+dy` | `(anchor.x, anchor.y)` |

The opposite anchor MUST remain fixed on cooperative targets. The selected edge/corner keeps its initial cursor offset; snapping the corner directly to the pointer would create a jump and is prohibited. Do not flip to a different corner or create negative dimensions if the pointer crosses the anchor.

Clamp width and height to at least 1 point before submitting. Honor target-provided size restrictions if reliably exposed, and always honor the actual size returned by the target. Do not assume public Accessibility exposes a universal min/max-size API. Never invent one. The app's actual minimum, maximum, aspect ratio, resize increments, and system restrictions take precedence over desired size.

### 8.3 Applying and reconciling Accessibility frames

Use public `AXUIElementIsAttributeSettable`, `AXUIElementCopyAttributeValue`, and `AXUIElementSetAttributeValue` with `AXValue` point/size payloads. Attribute writes can fail or be constrained; see [attribute mutability](https://developer.apple.com/documentation/applicationservices/1459972-axuielementisattributesettable) and [attribute writes](https://developer.apple.com/documentation/applicationservices/1460434-axuielementsetattributevalue).

For each resize transaction:

1. Set desired size, using the snapshot anchor to derive a desired origin.
2. Read the accepted size; recompute the origin from that accepted size and the same opposite anchor.
3. Set the recomputed position, then read back the resulting frame.
4. If the position write caused a further size change or the opposite anchor still differs, permit **one** additional corrective position write/readback. Do not iterate indefinitely.
5. Publish the actual accepted frame to overlays and diagnostics. Do not draw an unconstrained desired frame as if it were applied.

Separate AX position and size writes are not atomic; a transient intermediate frame may be visible. Steady-state anchor error on cooperative targets must be ≤1 point per axis after reconciliation. If macOS or the target constrains the accepted position or size, preserve the original target, corner, and pointer offset and keep the gesture active. Leaving the target window, crossing another window, or reaching a size/position limit MUST NOT end the gesture. Continue submitting geometry from the initial frame so reversing direction resumes control. Do not force the app to adopt unsupported geometry. Unrecovered AX errors, target destruction, and explicit cancellation still end the gesture.

On a transient AX cannot-complete response during an active update, allow one bounded recovery attempt on the same target. First reread the actual frame, then reconcile the original absolute request; a timed-out setter may already have taken effect. Invalid elements, permission denial, unsupported operations, or exhausted recovery end the gesture and stop writes to that target. On a successful write that returns unchanged geometry at a minimum/maximum boundary, do not treat it as a fault; continue accepting pointer movement so reversing direction can resize again. Compute future requests from the initial frame, not by accumulating rounded accepted deltas.

Coalesce pointer updates and target at most **60 frame transactions per second**, with at most one transaction running and one newest pending sample. Flush the latest eligible sample on ordinary completion; discard it on cancellation/suspension. Do not admit a new owned gesture until the previous gesture's final transaction/restoration has completed or been invalidated; a fresh down arriving during that short cleanup passes through. Keep the 50 ms process-wide lookup default, a 75 ms hover budget, and a 180 ms foreground target-admission deadline. Starting a gesture invalidates hover work so it cannot continue consuming the lookup queue. Active updates use an override on the exact target AX window: 100 ms per call initially and up to 250 ms after a cannot-complete response, bounded by a 450 ms total transaction deadline. Reduce each call timeout to its remaining budget, check generation before every read/write, and reset the target override to the global default on every exit. Check timeout-setting results. Log rate-limited retry/failure diagnostics with the operation name, without window titles or contents. Do not assume setting an application element's timeout automatically applies to its child window objects. Do not wait on a worker from the event callback. A slow app may reduce achieved frame rate; responsiveness of input and Settings takes priority. See [Accessibility messaging timeouts](https://developer.apple.com/documentation/applicationservices/1459345-axuielementsetmessagingtimeout).

### 8.4 Window moving

Moving is independently enabled by default. It always uses threshold activation; this version does not expose Immediate moving. Its threshold is **5 points** by default, adjustable from **1 to 30 points**, step 1, independent of the resize threshold.

Capture the initial pointer offset from the window origin: `(offsetX, offsetY) = pointer0 - origin0`. Each active update sets desired origin to `pointerNow - offset`, using the unchanged initial size. Do not resize, center, or snap the window. Use position-only AX writes and read back actual geometry. If the target itself changes size materially during moving, end the gesture instead of trying to force its old size.

The initial cursor offset stays constant while the target accepts requested positions. If macOS constrains movement, respect it; do not warp the mouse to compensate. Release Command or the initiating button to finish at the last accepted position.

### 8.5 Displays and window boundaries

Allow partially off-screen resizing and moving. Apply no application-imposed visible-frame clamp, snapping, tiling, or automatic rescue during a gesture. The pointer itself remains subject to the system's display bounds. Accept legitimate negative coordinates. Do not fight restrictions enforced by macOS or the target app.

If a display is added, removed, or rearranged during a gesture, finish at the last accepted frame, clear feedback, and require a fresh gesture using updated display transforms. Do the same on active Space change, screen lock, fast user switching, or sleep. Never transfer an in-progress gesture to another Space or target.

## 9. Event ownership, cancellation, and failure semantics

### 9.1 Event tap requirements

Use a session-level, active filtering `CGEvent` tap at a documented nonprivileged location, preferably head insertion. Do not use a HID-level tap requiring elevated privileges. Global `NSEvent` observation alone cannot provide the required suppression. See [event tap creation](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:)).

Observe left/right mouse down, drag and up, pointer motion needed for hints, modifier changes, tap-disabled signals, and keyboard events solely to recognize Escape and maintain a balanced Escape key pair when claimed. Do not decode, store, or log unrelated keyboard content. Forward unrelated key events immediately. Do not subscribe to scroll or extra-button events unless needed only to relinquish a pending sequence; they always retain normal behavior.

The callback's steady-state work MUST be bounded and allocation-light: read an immutable snapshot, update event state, enqueue work, and return the event or suppress it. No AX queries, disk access, permission prompts, AppKit calls, or synchronous worker waits. Aim for <1 ms typical and <2 ms p99 callback duration on the reference test machine.

### 9.2 State model

Only one manipulation may be owned at a time. States:

| State | Behavior |
| --- | --- |
| Idle | All unrelated events pass through; eligible down can start target resolution |
| Resolving | Provisionally hold the candidate down and that button's drag stream while the AX worker validates its target |
| Pending Threshold | Eligible target fixed; hold candidate sequence until threshold, release, or cancellation |
| Active Resize / Active Move | Consume initiating button sequence; schedule geometry updates |
| Draining | No more geometry updates; consume the remainder of an already-claimed sequence until its physical up |
| Pass Through Until Up | Candidate relinquished; forward the rest of that button sequence; do not recapture it |

Keep foreground provisional target resolution bounded to **180 ms**, with hover still limited to 75 ms. On a cache miss, query asynchronously; on deadline expiry, invalid target, uncertainty, or unavailable permissions, release the sequence normally and use Pass Through Until Up. Check deadline/generation between AX lookup calls; discard late results without starting additional lookup calls. A down/up completed before validation may be released normally, even in Immediate mode, to avoid delaying clicks. “Immediate” means no movement threshold after eligibility is established; it does not authorize blocking the tap on AX.

For an eligible threshold gesture, hold the initial down so the target app cannot begin its own drag. Keep only the original down and the newest coalesced subthreshold drag sample; memory must remain bounded during a long hold. On reaching the threshold, claim the sequence, discard the held ordinary mouse events, and begin manipulation. Do not send an ordinary down to the target first and then attempt to take it back.

### 9.3 Unclaimed click preservation and replay

If the button is released before activation, forward a balanced ordinary mouse sequence: original down, optional coalesced subthreshold drag, then up, in order, with captured coordinates, button identity, click count, flags, and coherent timestamps. If Command is released before activation, first release the held sequence so far, then pass the rest through. Do not manufacture an up while the physical button is still held just to simplify the state machine.

If an unrelated key, another mouse button, or an incompatible modifier arrives while provisional/pending, relinquish and release the candidate sequence **before** forwarding that new event. A lock/session-loss boundary or Escape instead discards an unclaimed candidate to avoid delivering a delayed click into a different context. Quitting follows the ordinary release path while the session is still valid; if it is no longer valid, discard it.

Use public event-posting APIs with copied events and a private application marker. Skip marked events in the interceptor to prevent recursion. Post replay through the tap proxy at the appropriate point when possible; otherwise use a single serialized posting path with explicit ordering and tagged events. Do not deliver replay directly to an arbitrarily chosen process. See [tapPostEvent](https://developer.apple.com/documentation/coregraphics/cgevent/tappostevent(_:)).

Ordinary Command-clicks and subthreshold gestures must retain their normal action wherever possible. Threshold mode necessarily delays delivery until activation is rejected or the button is released. Coalescing can change tiny drag paths; long-press timing, other tools' interception, rapid focus changes, and applications that reject synthetic input cannot be reproduced perfectly. State this limitation in help, and test Finder Command-selection and browser Command-clicks specifically. Do not promise bit-for-bit input transparency.

### 9.4 Claimed sequences and termination

After activation, consume the initiating down/drag/up sequence so the target does not receive a context menu, click, selection drag, or orphan up. If Command is released first, stop geometry and enter Draining until that button is physically released. Repressing Command before release MUST NOT resume or start a new operation. A second button or additional modifier ends the manipulation and drains the original owned button; unrelated input continues to pass through. Keep a separately owned Escape-key token until its matching physical key-up has been consumed, even if the mouse sequence finishes first; ignore auto-repeat Escape downs while that token is held.

| Event | Geometry result | Mouse/event result |
| --- | --- | --- |
| Initiating mouse-up while active | Apply newest eligible pointer sample, keep accepted frame, end | Consume the initiating up, complete owned sequence, and clear feedback |
| Command released while active | Keep last accepted frame; discard newer pending movement | Drain initiating button through up; pass modifier event |
| Escape while active | Cancel; attempt one bounded restoration to the original frame | Consume Escape down and matching up; drain initiating mouse button |
| Escape while pending/resolving | No frame change | Discard candidate; drain that physical button; consume Escape pair |
| Utility/gesture disabled, Suspend All, explicit quit | Keep last accepted frame | Stop admission; drain owned sequence where session access remains |
| Target closes, exits, becomes invalid, or permission disappears | Keep any frame already accepted; no writes to a replacement target | Remove feedback; drain if possible |
| Display/Space/session/sleep transition | Keep accepted frame; no rollback or target transfer | Clear local state safely; no replay into the new context |
| Tap times out or becomes disabled | Stop geometry and invalidate pending work | Cleanup first, then bounded recovery if still eligible |

Escape restoration is best effort using the same public AX methods, current constraints, and timeouts. It may fail if the target closed, access changed, or the original size is no longer accepted. Do not loop or modify another window. Restoring moving uses position only; restoring resizing may restore size and position. Log a restoration failure without showing a blocking alert during the drag.

Once a physical down has been consumed, never replay it as an ordinary click after manipulation has begun. No synthetic mouse-up is needed by the target for a down it never received. Track actual button state after exceptional tap recovery; if it is still held, continue draining before admitting another gesture. No state may consume future unrelated clicks indefinitely.

On normal suspension/disable, leave the tap alive only long enough to drain the owned sequence. On explicit quit, allow at most 500 ms of drain, then tear down and terminate; do not keep the process alive awaiting a user who continues holding a button. At forced tap loss/process termination, balanced delivery cannot be guaranteed because interception itself is unavailable. Clear application state, never synthesize a replacement click, and require a fresh physical down for the next operation.

## 10. Window Move & Resize settings and feedback

### 10.1 Required controls and defaults

| Setting | Default | Allowed values / dependency |
| --- | --- | --- |
| Enable Window Move & Resize | On | Utility-level switch |
| Resize Windows | On | Independent gesture switch |
| Resize Activation | Immediate | Immediate; After Small Drag |
| Resize Drag Threshold | 5 points | Integer 1–30; editor available only in After Small Drag |
| Edge Zone Size | 200 points | Integer 8–400; shared by resizing and moving; available when either gesture is enabled |
| Move Windows | On | Independent gesture switch |
| Move Drag Threshold | 5 points | Integer 1–30; threshold activation always used |
| Resize Visual Effects | On | Independent animation switch; static corner hints remain available |
| Resize Effect | Iridescent Energy | Iridescent Energy; Furious Lightning; Ember Flame |
| Move Visual Effects | On | Independent decoration switch; explicit window outline remains available |
| Move Effect | Blue Mist | Blue Mist; Aurora Veil; Starlight Swirl; Cartoon Wind |
| Animated effects | On | Master animation switch; Reduce Motion overrides without changing saved values |
| Change Cursor During Gestures | On | Boolean; includes eligible Command hover and active gesture |
| Show Corner Hints | On | Boolean; selected corner after Command + right-button resize activation |
| Show Window Outline | Off | Boolean; actual accepted frame during active resize or move |
| Reset Window Move & Resize | Action | Confirm, then restore this utility's defaults |

Help text MUST state fixed Command/right-button and Command/left-button shortcuts, the shared boundary between the outer resize band and moving centre, threshold click-delay limitations, finish on Command/button release, Escape restoration, inactive-window behavior, and off-screen allowance.

The 5-point movement threshold is not linked to resize activation or its threshold. A change to resize Immediate MUST NOT change moving behavior. Settings changes are persisted immediately; visual feedback preferences may update during an active gesture, but geometry/activation parameters remain the gesture's initial snapshot. Disable and suspension always terminate immediately as defined above.

### 10.2 Cursor and overlays

Both gesture sections expose their own saved effect selection, including No Effect. Keep the dropdowns editable regardless of the gesture switch, Animated effects, or Reduce Motion; those controls govern playback. Command-gesture resize animation also requires Show Corner Hints. No Effect stops that gesture's animated visual while leaving the separate hint and outline preferences available. Original effects remain defaults for existing installations; reset restores those choices and turns ordinary window-drag effects off.

Furious Lightning maintains eight independently timed electrical fingers shooting outward from window edges. Pinned roots hold a spot until that finger collapses; walking roots change speed/direction chaotically and can cross perimeter corners. Each tip independently alternates between slow probing and sharp sweeps toward new targets. Finger lifetimes, mode-change timers, walking timers, and random streams are separate. Taper the leader from a broad white-hot base to fine violet-white streamers. Preserve proximal channel segments while rebuilding distal routes through irregular fractal growth. Tip steering must not rotate an entire fixed polyline. Independently timed restrikes change internal segment geometry and branch topology, including secondary twigs; briefly blend the previous discharge as a faint afterimage. Small radial streamers and a compact violet glow form the attachment corona. Collapse extinguishes the existing crooked route back toward the root while its strength fades. Release prevents replacements and lets individual fingers and sparks expire. Ember Flame retains warm rising turbulence. Moving alternatives include green-violet Aurora Veil curtains, rotating Starlight Swirl points, and Cartoon Wind. Effect changes retain the previous style in its own departure layer while the new style starts. Reduced Motion and disabled animation use static feedback and stop animation work.

Cartoon Wind is an instanced particle field with diffuse grey-white ribbons, solid curved strips, dust, and sparse warm-coloured leaves. Its emission rate is 580 particles per second and its live limit is 1,680, both exactly four times their original values. Spawn a front wider/taller than the target window, upstream of it. Each particle owns a fixed world-space birth origin, velocity, material, age, and finite lifetime. Window position and vector changes affect future emissions; they never rotate or relocate existing particles. Smooth the emitter's turn and ramp emission, allowing old and new vectors to coexist. Keep the centre transparent. Release stops emission and allows the particles' remaining lifetimes to finish, up to 2.6 seconds. Retain previously used display surfaces so old wind can continue outside the current target region. Interior mist styles retain their window-edge fade. Wind and electrical arcs use bounded sprite/segment buffers on the existing click-through full-display surfaces; no effect captures window contents or intercepts input.

When enabled and Command is held over an eligible resize corner, show the appropriate diagonal resize cursor; over an eligible moving interior, show an open-hand cursor, changing to closed hand during active moving. Use public `NSCursor` capabilities; create a static custom diagonal cursor asset if the SDK lacks a suitable public cursor. Do not use private cursor selectors, hide the pointer, or warp it.

Cursor changes outside the app are best effort: another app may replace the cursor. Do not enter a high-frequency race with it. Restore cursor ownership on every exit path, including modifier release, hover exit, permission loss, suspension, errors, sleep, and quit. If cursor feedback cannot be reliable on a supported configuration, retain gesture function and document the visual limitation.

Resize corner hints and animated effects first appear only after an actual Command + right-button resize gesture activates. Command-only hover may change the cursor, but must not show a corner marker, prepare an effect renderer, or start an animation timer. After Small Drag defers resize visuals until its threshold is crossed. Established idle feedback and natural dismissal after a completed gesture remain available. Do not outline every window or show hints for unsupported targets. The optional active outline follows the actual accepted AX frame and supports both resizing and moving. No screen images or window content are captured.

Use borderless, transparent, nonactivating AppKit panels/windows with `ignoresMouseEvents = true`. They must never become key/main, steal focus, enter target hit testing, or intercept input. Use a public window level that keeps hints visible above the target without covering security prompts or unrelated system UI. Split/clamp drawing per display as necessary; do not visually connect across gaps between displays.

Use semantic accent color, an approximately 2-point outline, and accessible contrast. Respect Reduce Motion with no pulsation or animated resizing of hints. Hide all feedback if the session is inactive, the feature is unavailable, or Command is not held; the active outline may remain only until the gesture ends. Do not add sounds or global notifications.

## 11. Preferences, migrations, and resets

### 11.1 Storage

Persist application preferences in the application's standard UserDefaults domain, keyed by a stable bundle identifier. Use typed accessors and register defaults once before runtime reconciliation. No database or document package is needed. The release owner must choose the organization's actual reverse-DNS bundle identifier before signing and keep it stable; this specification does not invent organizational identity.

| Key | Type | Default |
| --- | --- | --- |
| `preferences.schemaVersion` | Integer | 1 |
| `global.suspendAll` | Boolean | false |
| `windowResizer.enabled` | Boolean | true |
| `windowResizer.resizeEnabled` | Boolean | true |
| `windowResizer.resizeActivation` | String enum | `immediate` |
| `windowResizer.resizeThresholdPoints` | Integer | 5 |
| `windowResizer.cornerSizePoints` (legacy storage key for shared Edge Zone Size) | Integer | 200 |
| `windowResizer.moveEnabled` | Boolean | true |
| `windowResizer.moveThresholdPoints` | Integer | 5 |
| `windowResizer.changeCursor` | Boolean | true |
| `windowResizer.showCornerHints` | Boolean | true |
| `windowResizer.showWindowOutline` | Boolean | false |
| `windowResizer.animatedEffects` | Boolean | true |
| `windowResizer.resizeEffect` | String enum, including `none` | `iridescentEnergy` |
| `windowResizer.moveEffect` | String enum, including `none` | `blueMist` |
| `windowResizer.normalWindowEffects` | Boolean | false |
| `general.launchAtLoginRequested` | Boolean | false; Release login intent only |
| `onboarding.assistantVersion` | Integer | 0 until first deliberate presentation |
| `onboarding.assistantDisposition` | String enum | `notStarted`, then `skipped` or `completed` |
| Standard AppKit frame-autosave data | AppKit-managed | No initial saved frame |

UI selection, search text/results, current gesture, runtime failure counters, and permission grants are not saved as functional preferences. Request definitions and bounded response history persist in private Application Support storage.

Reject wrong types, unknown enum cases, and nonfinite numeric input. Clamp numeric values loaded from preferences to documented limits; show a one-time nonblocking diagnostic if repair was needed and log the repair. User-entered out-of-range numbers are rejected inline rather than silently clamped. A malformed key must not crash startup or reset unrelated preferences.

Schema migrations are small, ordered transformations in the preference store. Preserve unknown future keys; never delete the entire defaults domain as a migration shortcut. Persist migrated schema version only after the corresponding transformation succeeds. If the stored schema is newer than supported, preserve it and avoid destructive migration; use safe known values and show an unsupported-preferences warning.

### 11.2 Reset behavior

All resets use a native confirmation sheet identifying the exact scope, with Reset and Cancel. Navigation to a reset result never confirms it.

- **Reset Window Move & Resize:** end an active gesture at its accepted frame, restore only `windowResizer.*`, and reconcile eligibility. Preserve master suspension, login intent, assistant state, and logs.
- **Reset Recurring HTTP:** cancel requests, remove definitions/history, and disable the module.
- General has no Reset All Preferences action or corresponding search destinations.

Cancel performs no mutation. Apply a reset as one coordinated state change to avoid briefly starting features between individual key changes.

## 12. Launch at login and distribution

### 12.1 Release-only preference

Provide **Launch JTweakz at Login**, off by default, only in Release builds eligible for distribution. Compile out both its control and registration-changing code from other builds. Do not expose a build/environment selector or runtime management page.

Use `SMAppService.mainApp` to register/unregister the existing main app; do not create a separate login executable. The OS is the authority for actual registration state. Show enabled, disabled, requires approval, not found, and failure states distinctly, with an Open Login Items Settings action if approval is needed. Preserve requested intent separately from actual state. See [SMAppService mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp) and [service registration](https://developer.apple.com/documentation/servicemanagement/smappservice/register()).

Register only after an explicit toggle action in an installed, correctly signed Release app in a supported Applications location. If the app is running from a read-only image, a temporary/translocated location, or another unsuitable location, disable the preference with instructions to move it to Applications. Do not silently copy or relaunch it elsewhere. Ordinary startup must not repeatedly re-register or override a change the user made in System Settings.

Turning the preference off unregisters it; it does not quit the current process. Quitting leaves the preference as configured for the next login. Saved Suspend All always wins on login startup. Login launch opens no Settings window; missing permissions follow the same once-per-launch request policy as a deliberate launch.

### 12.2 Direct delivery

Distribute a signed `.app` in a downloadable disk image, with clear drag-to-Applications instructions. The distribution owner supplies the real Team ID, bundle ID, version, and build number before shipping. Keep these identities consistent so saved preferences, login registration, and system permission association remain stable.

Sign with Developer ID Application, enable Hardened Runtime, include secure timestamps, notarize through the current supported Apple workflow, staple the applicable notarization tickets, and validate the exported app and final disk image. Do not ship development-only signing entitlements. Use only entitlements actually needed by the chosen public APIs. See [Apple’s notarization requirements](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) and [packaging guidance](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).

Test a quarantined download on a clean user account or Mac, including first launch, installation in Applications, permission grant, silent login launch, reopen, and explicit quit. Test offline opening of the stapled distribution. Manual installation of a newly distributed application version is sufficient for this product scope.

## 13. Recurring HTTP

The former Reoccurring Scripts preview is replaced by functional HTTP/API requests. The HTTP module does not download or launch executable scripts. The complete behavior, controls, lifecycle, validation, data retention, and HTTP limits are specified in [Recurring HTTP](Docs/RecurringRequests.md).

The module starts disabled with no sample requests or fictional history. New requests are Manual Only. Run Once works without a schedule when the module is enabled and Suspend All is off. Optional interval and daily local-time scheduling belongs to the application process; no request worker or background transfer session may outlive Quit. Missed runs are skipped.

## 14. Logging and local data

### 14.1 Normal logging

Logging is always **Normal**, with no verbosity selector in this release. Write UTF-8 plain-text files under `~/Library/Logs/Jimmy Tweaks/`. Use one serialized writer and daily UTC file names such as `Jimmy-Tweaks-2026-10-29.log`. Rotate at UTC midnight; if a file reaches 5 MiB, start a numbered segment for that date. Use owner-only directory/file permissions where supported.

Each line includes an ISO 8601 UTC timestamp, severity, component, stable event name, and concise human-readable message. Include app version/build and a process-session identifier at startup. Log:

- Launch reason, shutdown, and preference schema migration/repair.
- Suspension, relevant preference changes, permission transitions, engine state transitions, and retry outcomes.
- Gesture start/end/cancel, operation kind, selected corner, duration, and coarse failure category.
- AX errors, unsupported-target summaries, event-tap disablement, restoration failure, and log I/O errors.

Do not log every pointer sample or geometry write. Rate-limit repeated target errors to one detailed entry per target/error category per 60 seconds, with a count summary. Avoid retaining window references just for logging. HTTP request payloads and responses are excluded from general logs.

Do not log typed keys, window titles, document names, window contents, full pointer traces, user-entered script URLs/content, credentials, or personal file paths. A target bundle identifier and AX error code are sufficient for routine compatibility diagnostics. Logs stay local and are never uploaded automatically.

### 14.2 Seven-day retention and opening logs

Retention is a rolling **168 hours**. On startup, rotation, and once per hour while the agent is running, delete only app-owned closed log segments whose newest recorded event is older than the cutoff. For a closed segment straddling the cutoff, atomically rewrite it with only records at or after the cutoff, preserving its plain-text format. Use recorded UTC timestamps, with file modification time as a fallback for a damaged/empty segment. After a successful cleanup, no retained parseable record is older than seven days; hourly cleanup may leave expired records for up to one hour while running. Files are cleaned on the next launch when the app was not running.

Do not delete arbitrary files in the directory or rewrite an active file. Rotate first if an inactive-over-seven-days file is reopened, then clean it. Handle clock jumps conservatively: close/rotate an active segment if the new cutoff would expire its contents, preserve future-dated records until their timestamps become eligible, and do not loop on deletion failure. Write/prune failures remain visible as Logging errors and must never delete the only valid copy of a retained segment. Retention and rotation are log maintenance only.

**Open Log File** MUST flush the current writer and open the current plain-text file through `NSWorkspace` using the user's default text application. It MUST NOT invoke a shell or redirect the user to a system log viewer. Create today's file with a startup/header entry if necessary. **Reveal Logs Folder** reveals the directory in Finder. These actions are available from Status and Logging even when window features are suspended or unavailable.

Logging failure MUST NOT stop window manipulation. Keep a bounded in-memory diagnostic buffer of at most 200 records, expose a nonblocking Logging error with Retry/Open Folder where meaningful, and rate-limit attempts to re-open the writer. Do not recursively log logger failures. Open Log File reports a readable error if no accessible current file can be created/opened.

### 14.3 Data inventory

Persistent local data includes UserDefaults, Settings frame-autosave data, retained logs, and app-owned request definitions and bounded responses. Runtime caches contain transient AX references and geometry; clear them on relevant process/session changes. Request payloads remain local except when sent to the configured endpoint.

## 15. Focused verification and acceptance criteria

### 15.1 Test strategy

Use deterministic tests for geometry, gesture state/event ordering, preference validation, search matching/navigation metadata, retry budgets, and log retention. Use a small native test window fixture capable of accepting, clamping, rejecting, delaying, and invalidating AX attributes. The fixture is test tooling, not a shipped helper. Test real application compatibility manually on supported macOS 27 hardware; do not substitute synthetic tests for permission, cursor, or target-app behavior.

Avoid broad UI snapshot suites. A compact smoke test for Settings navigation, search empty state, persistent suspension, and request lifecycle boundaries is sufficient, supplemented by the targeted matrix below. Tests must exercise outcomes and event invariants rather than mirror internal class structure.

### 15.2 Required acceptance matrix

| ID | Scenario | Pass condition |
| --- | --- | --- |
| A01 | First deliberate launch with no grant | One Settings window and skippable assistant; no working-utility claim before access |
| A02 | Skip, close, reopen assistant | Settings usable; skip persists; relaunch guidance available without repeated prompts |
| A03 | Grant/revoke access while running | Enable eligible features automatically on grant; stop safely on revocation; suspension remains authoritative |
| A04 | Background/reopen/quit | Settings close leaves process running; deliberate reopen returns one window; explicit quit terminates |
| A05 | Suspend during pending/active gesture; relaunch | No new writes after in-flight request; safe event cleanup; saved suspension remains on |
| A06 | Per-utility and gesture switches | Resize/move operate independently; saved intent survives missing permissions and suspension |
| A07 | All four resize corners | Correct signs and origin formulas; opposite anchor steady within 1 point on cooperative targets |
| A08 | Immediate resize click/drag | Eligible click consumed; no context menu; motion starts without a drag threshold |
| A09 | Threshold boundary | 4.99 points stays pending at threshold 5; 5.00 activates; diagonal Euclidean displacement and independent settings correct |
| A10 | Moving | Interior Command + left-drag keeps initial cursor offset and size; default 5-point threshold, configurable independently |
| A11 | Normal input preservation | Plain clicks/drags, nonqualifying modifiers, wrong buttons, edge/title-bar left drags, Finder Command-selection, browser Command-clicks work; no duplicate down/up |
| A12 | Finish/cancel | Mouse-up and Command release keep frame; Escape attempts restoration; re-pressing Command during drain does not restart |
| A13 | Unsupported windows | Nonresizable/movable-only, dialogs, floating panels, sheets, minimized/full-screen/system/own-app windows handled according to capabilities |
| A14 | App-imposed constraints | Minimum/maximum, aspect ratio, incremental sizing, and rejected position respected; no negative dimensions or correction loop |
| A15 | Focus | Resizing/moving an inactive cooperative window leaves its app inactive and stacking unchanged |
| A16 | Multiple displays | Fractional/negative coordinates, different scales, stacked layouts, cross-display drag, partial off-screen frames; no coordinate jump |
| A17 | Environmental transitions | Space change, display removal, sleep/wake, lock, fast user switch safely end gesture and revalidate |
| A18 | Target stalls/dies | AX timeouts cannot block input/Settings; no stale work hits another target; ordinary next click works |
| A19 | Tap failure | Bounded 1/2/4-second recovery and rolling cap; exhaustion shows Failed; Retry works; no infinite restart |
| A20 | Feedback | Correct corner/hand cursor; optional hints/actual-frame outline; no focus/input capture; clean teardown on every exit path |
| A21 | Search | Labels/descriptions/keywords/diacritics/token ranking; per-control navigation/highlight; disabled controls; empty state; Escape; no action accidentally executed |
| A22 | Native UI accessibility | Keyboard-only navigation, VoiceOver labels/values/reasons, light/dark, increased contrast, Reduce Motion; all content reachable at minimum window size |
| A23 | Preferences/reset | Immediate application; range/type repair; unknown enums; scope-correct resets; Cancel no-op; reset does not erase permission grants/logs |
| A24 | Login preference | Exists only in eligible Release app; actual OS registration reflected; silent startup honors suspension; user OS changes not overridden |
| A25 | Request lifecycle | Run Once and schedules send configured HTTP requests; suspension, sleep, removal, and Quit cancel work; no request worker outlives Quit |
| A26 | Request presentation | Manual/default state, HTTP editor, optional schedules, real response history, validation, empty states, reset, and persistence |
| A27 | Logging | Plain-text file opens; retention/segments/cutoff verified with a controlled clock; no pointer/key/content leakage; I/O failure nonfatal |
| A28 | Distribution | Correct signature, Hardened Runtime, notarization and stapling; clean-account quarantined and offline launch; installed reopen/login behavior |

### 15.3 Representative manual compatibility set

Exercise at least Finder, Safari or another native browser, TextEdit, Terminal, System Settings, one application using a non-AppKit UI framework, and native fixture dialogs/panels. Include active and inactive windows, overlapping windows, a constrained-size window, and a target that changes its own frame during a gesture. Publish supported behavior and known incompatibilities from observed results; do not advertise universal compatibility.

Test ordinary Command-click and rapid double-click sequences with a mouse and a trackpad. Include Command released before button-up, Escape followed by continued physical hold, a second mouse button during drag, tap loss during hold, and replay markers passing through other event taps. Verify that no post-cancellation geometry sample runs late.

### 15.4 Performance and reliability targets

- On a declared Apple silicon reference machine, background idle CPU should average below 0.5% of one core over five minutes, excluding deliberate interaction and OS activity.
- No continuous window enumeration or pointer-rate AX queries when Command is not held and no gesture is active. Hover checks while Command is held are coalesced to at most 20 Hz.
- On the cooperative fixture, target pointer-to-accepted-frame latency is ≤50 ms p95 during ordinary dragging. Treat the 180 ms admission deadline separately. Report real-app latency rather than claiming the same guarantee for unresponsive targets.
- No unbounded event buffers, retry loops, retained AX objects, or growth in overlay windows across 500 consecutive gestures.
- Settings remains responsive during target AX stalls, log failures, and retries. Suspension and Escape must enqueue termination without waiting on AX.
- Request work requires an enabled module and an explicit Run Once or enabled due schedule. Quit leaves no request timers or transfers.

## 16. Resolved edge decisions and platform constraints

The following choices make unspecified behavior concrete and are normative for this version:

| Topic | Resolution |
| --- | --- |
| Window coverage | All capability-eligible windows, including independent dialogs/panels/sheets; protected or unsupported elements pass through |
| Off-screen geometry | Allowed; no application-imposed screen clamp |
| Settings count and edits | One window; immediate valid edits; per-utility and application preference resets |
| Resize corner selection | Inward 200-point squares, adjustable 8–400; nearest-corner tie rule |
| Moving region | 12-point interior inset plus title-bar/content exclusion, fallback 32-point top exclusion |
| Resize activation | Immediate default; optional threshold mode with independent default 5, range 1–30 |
| Moving activation | Always threshold-based, independent default 5, range 1–30; no Immediate moving selector |
| Threshold reference | Euclidean displacement from original down; initial frame/pointer retained on activation |
| Additional modifiers | Initial Shift/Option/Control disqualify; adding one ends active manipulation |
| Ordinary release | Keep accepted geometry; Command release drains remaining owned button sequence |
| Escape | Best-effort original-frame restoration after activation; discard unclaimed candidate before activation |
| Suspend/disable/environment change | Keep last accepted geometry; no automatic rollback |
| Mid-gesture preference changes | Geometry settings apply next gesture; disable/suspend act immediately; visual switches may update live |
| Feedback defaults | Cursor and corner hints on; active window outline off |
| Permission recovery | Automatic when enabled/eligible; no forced restart by design; no repeated automatic prompting |
| Engine failure | Three bounded retries, then visible Failed; target-specific unsupported behavior is not a global engine fault |
| Request persistence | Private local definitions and bounded response history; no workers or transfers after Quit |
| Log retention | Rolling seven-day cutoff; delete expired closed segments, prune the boundary segment, run cleanup hourly and at startup |
| First-run guidance | First deliberate open only; skipped/completed state saved; relaunchable at any time |

Public AX APIs cannot atomically change size and position, force another app to accept arbitrary frames, or reliably expose every app's min/max size. Public input interception cannot guarantee perfect replay through every third-party input tool, secure input context, or forced permission/tap shutdown. Global cursor ownership can also be contested by the target app. The implementation MUST handle these limits with bounded work and truthful status/help rather than private APIs or unsupported guarantees.

The deployment target is a product requirement. Validate actual behavior and permission labels against the shipping macOS 27 SDK and tested OS versions. Earlier Apple documentation establishes the public API contracts cited here; it does not prove version-specific behavior on every future point release.

## 17. Implementation completion checklist

The application is ready for delivery only when:

1. Lifecycle, one-window native Settings, persistent suspension, and truthful effective state are implemented.
2. Every Settings/action control is represented in the local metadata catalog and result navigation works without executing actions.
3. The skippable, relaunchable permission assistant and live capability reconciliation work on a clean account.
4. All four anchored resize corners, independent moving, event ownership, replay, termination, and failure paths satisfy the focused tests.
5. Optional cursors/overlays never intercept input or activate the target.
6. Defaults, resets, normal logging, logfile opening, retention, and Release-only login preference meet this specification.
7. Recurring HTTP sends configured HTTP requests, supports manual-only operation, and cancels all requests/timers on Quit.
8. The signed and notarized distribution passes installation, clean launch, reopen, login, and offline validation.
9. Observed target-app compatibility limits and the tested OS/toolchain/reference hardware are recorded with the delivered build.

No application code is included in this specification deliverable.


## 18. Awake & Sleep and installation lifecycle

Awake & Sleep is a separate Activity with matching flask menu controls. Keep Awake presets are 30 minutes, 1, 2, 3, and 5 hours plus Indefinitely; Sleep After and Shut Down After presets are 1, 5, 10, and 30 minutes plus 1, 3, 5, and 10 hours. All three provide Custom hours/minutes. Run one session at a time with monotonic deadlines, visible remaining time, cancellation, and optional saved Keep Display Awake (off by default). Sleep/shutdown sessions prevent idle sleep and show a cancellable warning during their final 30 seconds. Keep Awake expiry only releases sleep prevention. Quit, suspension, logout/session switching, or actual sleep cancels the session; never execute an overdue action on wake or relaunch.

Use IOKit assertions for idle system/display sleep. Closed-lid support is optional and requires an administrator-approved, notarized SMAppService launch daemon. Its authenticated XPC interface only acquires, renews, releases, or prepares to remove a lease. Preserve and journal the previous SleepDisabled value before using fixed `pmset -a disablesleep` arguments. Renew every five seconds, expire after twenty seconds without renewal, and restore after termination, crash/restart, cancellation, or uninstall. Remove the journal and its private root-owned directory after successful restoration. Never expose arbitrary root commands. Report failures and unsupported configurations. Manual Stop & Sleep Now releases the override before requesting sleep. For shutdown, send the standard loginwindow event while retaining the override to avoid sleeping a closed laptop before the request is delivered; release on termination, cancellation/failure, or after thirty seconds if shutdown did not complete. Never force power-off.

Before starting feature controllers, retire older app instances with the same bundle identity. Track the bundled helper's code hash and app location; for updates restore/quiesce, await completed unregistration, then register the replacement. Persist interrupted re-registration intent for retry. Do not install a previously unconfigured worker or clear user preferences during a normal update.

The Service Management `notFound` status is not proof of a previous installation. Do not automatically unregister or register a missing helper at launch. Defer replacement while approval is required, including when consent was revoked. Preserve genuine interrupted-update intent, discard legacy retry flags without an installation record, and still require recovery when a missing/unapproved helper has an unresolved sleep-restoration journal.

Permissions exposes **Reset permissions and uninstall workers**. Its confirmed action stops features and owned actions, restores sleep settings/absorbed icons, removes power/login registrations, resets only this app's TCC permissions, closes logging permanently, removes the app's preference domain, logs, caches, and saved application state, and quits. Keep the app bundle. If worker removal or permission reset fails, report the remaining work and preserve saved preferences for retry. This supersedes the earlier permission-only testing reset; other applications and macOS audit/history records are outside the cleanup boundary.

## 19. Recurring Scripts

Recurring Scripts is an independent activity for local executable scripts/programs with a separate editor, shell-syntax arguments, working directory, configurable shell (default zsh), internal or appended file output, optional timeout, and the existing interval/daily scheduling behavior. Its full contract is in [Recurring Scripts](Docs/RecurringScripts.md). Disabling, suspension, sleep, and session changes pause new runs while active runs may finish. Cancel, Remove, Reset, timeout, and Quit stop commands and their owned process groups; Quit waits for cleanup. External output files are never deleted by reset or fresh-install cleanup.

## 20. Timely Helper

Timely Helper is an Activity for short, sequential schedules. Use a native spreadsheet-style table with tight 26-point rows, zero intercell spacing, horizontal/vertical grid lines, column headers, and borderless editable title/duration cells. Columns hold the activity icon, title, Duration, Notification Sound checkbox, and a removal button; omit reorder arrows. Drag activity rows to reorder, animating neighboring rows into position and showing an insertion line. Commit the editor order only on a valid drop; right-click during dragging, Escape, or a drop outside the table cancels and restores the original order without opening a menu. Preserve ordinary text editing, icon picking, and checkbox clicks. Right-click an activity for Duplicate and Delete, targeting the clicked row. Duplicate inserts an identical activity immediately below with a new UUID; Delete removes it immediately, including the last row. These edits require explicit Save and do not alter active playback. Put a brief wrapping format guide directly above the table. Accept `h:mm` (hours and minutes), `h:mm:ss`, and decimal `h`, `m`, `s` units in descending order without repeats, with optional spaces or commas between units and case-insensitive suffixes (for example `1.5h`, `1h 30m`, `1h,30m`, `1.5m`, `1m30s`). Trim surrounding whitespace. Durations must total positive whole seconds, up to 999:59:59; colon minutes/seconds must be 0–59. Bare numbers and fractional-second totals are invalid. Update totals while typing and normalize valid entries to `hh:mm:ss` when editing finishes; leave invalid text visible with error styling. Play starts immediately; never ask for a start clock time or require a schedule name. All rows need a title and valid duration before Play or Save. Place Saved Schedules at the top, with icon-only New, Save, Delete, and Reset buttons to the right of its dropdown; provide tooltips and accessibility labels. Save asks for a nonempty name; named schedules persist locally under `timelyHelper.savedSchedules.v1` in UserDefaults. Saved templates and playback are independent copies. Editor changes require explicit Save; corrupted saved data is preserved until an explicit saved-schedule reset.

Provide 80 original, small code-native cartoon icons with practical domestic, trades, computer, study, health, and recreational subjects, rendered at a nominal 64×64. Clicking a row icon opens a text-searchable popover. Keep a static in-program catalog of titles and aliases. Match whole normalized words/phrases in the activity title, preferring the longest matching phrase with stable ties. Update automatically as the title changes until a manual icon is chosen. Offer a picker action to return to automatic matching.

Run one sequence in the application process using elapsed monotonic time. Automatically advance at each duration boundary; coalesce delayed callbacks to the currently relevant activity rather than producing a storm of expired notifications. Pause/Resume, Skip, and Stop are available in Settings. The flask menu contains one live row showing the current activity icon, title, hh:mm:ss remaining time, and an icon-only Skip to next button from left to right. Give the button visible hover/press feedback, activate it only on a real mouse press (never on hover), and give it the tooltip “skip to next” and disable it when there is no active schedule or playback is unavailable. Remove the separate Timely Helper…, Pause Schedule, Skip Activity, and Stop Schedule menu actions. Clicking the Timely Helper heading or the activity area toggles an inline schedule expansion without closing the flask menu; the Skip button remains independent. Put a right/down disclosure arrow to the left of the current activity and draw the expanded schedule on a darker inset background without an outline. Keep the duration beneath each title in small grey text, with a separate right-aligned clock time on that same line using h:mm AM/PM without seconds or a prefix. Clicking the current activity inside the expansion also collapses it. Keep past activities visible in grey, identify the current activity, and show each activity’s duration plus projected start times for upcoming activities and the current activity’s end time. Include the projected completion time, bound the expansion height with scrolling for long schedules, and retain the all-grey schedule after completion until Stop or another Play. Derive wall-clock projections from the monotonic run snapshot and remaining time; pausing must label estimates as assuming resume now. Show projected completion in the Settings Now Playing card, using the selected valid editor schedule if playback is idle (labelled as starting now). Use h:mm AM/PM without seconds for projected clock times; include a calendar date for completion estimates on another day and preserve dates in row tooltips. Sleep, user-session departure, and Suspend All freeze remaining time; resume only after all automatic pause reasons clear, retaining a manual pause. Closing Settings does not stop playback. Quit stops all timers and popups. Do not restore active playback on relaunch.

Show a nonactivating custom popup 18 points inside the top-right visible display corner. It contains the completed activity's icon/title, a custom bright-blue right arrow (54×72 points, taller than wide and at least as large as the 48-point activity icons), and the next activity's icon/title/duration. Include the whole schedule's projected completion time, using h:mm AM/PM and a date on another day; completion cards show the completed time. Add a Snooze button beside a duration dropdown offering 1m, 5m (default), and 10m. Snooze dismisses the card, holds the just-finished activity for the selected interval, and repeats its transition notification afterward. Shift only the active run by that interval, retaining the continuation's elapsed progress; never change saved schedules, activity durations, or the Settings editor. Support repeated snoozes and snoozing the completion card. Sleep, suspension, and manual pause freeze the snooze countdown; Skip ends the snooze, and Stop or Play clears it. Show a short encouragement line chosen from local pools for study, breaks, general activities, and completion, excluding the previous message; include it in the accessibility announcement. Pair it with a randomly selected 44-point, code-native cartoon companion from 42 smiling object drawings spanning flowers, stars, gems, stones, trees, space objects, weather, fruit, vegetables, and treats. Exclude the previous companion on each new notification and cache the 64-point source drawings. Keep the compact companion/message group centered. Keep it until dismissed or replaced by another transition. Completion shows the finished activity and a completion message. Do not steal focus, delay progression for acknowledgement, or require notification permission. Dismissal affects only the popup. The J status item expands to show rounded-up minutes remaining, seconds during the last minute, and a paused marker when frozen. Its tooltip provides the current task and full countdown. It returns to its usual size after Stop/completion, and hiding it never stops the sequence.

Each activity has a Notification Sound checkbox, off by default, that rings when that activity finishes or is skipped, including the final activity. Keep one shared sound selector and Preview button in a Notifications section above the activity designer. Add a horizontal Notification volume slider with a percentage readout, ranging from 0% (silent) to 100%, defaulting to 100%; persist it under `timelyHelper.notificationSoundVolume.v1` independently of schedules. Preview and activity notifications use the selected volume. Persist the sound name independently under `timelyHelper.notificationSoundName.v1`; default to Glass. Older saved rows without the checkbox field decode as unchecked. For nonzero volume, play sound clips at full gain on the captured output device, temporarily setting controllable output channels to the selected volume and clearing mute. At 0%, skip sound playback and output changes. If hardware volume is unavailable, apply the selected gain in software. Restore the prior channel gains and mute settings after completion, playback failure, replacement, pause, sleep, suspension, Stop, and Quit. Preserve manual changes during the clip and identify devices by UID when restoring after output switches. Report fixed-volume devices and audio failures without stopping the schedule. Preview follows the same selected-volume policy and is unavailable during suspension.
