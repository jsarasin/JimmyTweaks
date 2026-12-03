# Running tests

Choose the smallest relevant group with `Scripts/test.sh GROUP [GROUP ...]`.
No arguments, `--help`, and `--list` show usage without building or running tests.
`all` explicitly runs every regression group once. Repeating a group or combining
it with `all` does not execute it twice. New features belong in an existing group
unless they need a different environment or execution mode.

| Group | Coverage |
| --- | --- |
| `core` | Geometry boundaries, gesture state, frame transactions, mouse particle simulation, preferences, search, retry, logging |
| `boundaries` | Source/API boundaries and bundle configuration |
| `engine` | AX recovery, event replay, cancellation, owned-process shutdown |
| `permissions` | Permission coordinator state and explicit request behavior |
| `awake` | Power actions, leases, worker recovery/update/removal, degraded Settings |
| `timely` | Schedule timing, persistence, notification audio restoration, inline menu, editor; independent bedtime sessions, cutoff/DST, snooze/keyboard controls, availability, and artwork |
| `shortcuts` | Shortcut matching, concurrency, sequential actions, cancellation |
| `scripts` | Script persistence, execution, environment, process groups, timeout, editor |
| `requests` | HTTP persistence, scheduling/DST, loopback transport, cancellation, editor |
| `settings` | Search/navigation, permission controls, recorder ownership, effects UI, close/reopen |
| `icons` | Icon Absorber previews, native menu routing, suspension, failure state |
| `snow` | Snow simulation, cursor, rendering, lifecycle |
| `christmas` | Decorations, Santa/Yeti encounters, seasonal controls and rendering |
| `fireplace` | Hearth layout/rendering, Dock geometry, lifecycle, Settings controls |
| `desktop` | Owned-window geometry, pointer routing, mouse effect overlays/lifecycle/rendering, status-item audio callbacks, DDC volume/routing/mute with fake hardware, icons |

Native groups share one cached executable. The cache checks the complete input
list, source modification times, compiler version, SDK path, and compiler flags;
added/removed files and failed builds cannot silently reuse a stale executable.
Every invocation gets a fresh scratch directory. The latest path is recorded in
`build/Tests/latest-run.txt`. Native runs must emit their final success marker:
an early exit from unavailable AppKit services does not count as success.

Graphics, layering, and performance checks remain opt-in through `check-effects.sh`,
`check-fire-storm.sh`, `check-rain.sh`, `check-snow-storm.sh`,
`check-fireplace.sh`, and `check-snow-storm-performance.sh`. Their compilation uses
the same cache helper. `check-fireplace.sh --headless` and
`check-snow-storm.sh --christmas` are aliases for regression groups; do not run both.
Real Icon Absorber service checks retain their isolated runner and helper process.

# November 30 audit

- Removed the feature-suite calls from the Settings smoke harness. Settings smoke
  now tests Settings; `NativeTests` dispatches selected features.
- Removed the request and snow runner files that only forwarded to existing suites.
  Combined Awake & Sleep and desktop entry points into the shared runner while
  retaining their unique worker, degraded-startup, and native callback checks.
- Moved fireplace Settings checks into the fireplace group; GPU checks no longer
  repeat them. Removed the read-only Terminal diagnostic, which asserted nothing.
- Replaced 5,292 coarse geometry grid checks with 972 deliberate boundary,
  corner, and interior probes. Reduced 500 seeded random resize samples to 32,
  keeping all four corners and the explicit oversized/clamped/negative-coordinate
  regressions. Core checks decreased from 7,745 to 1,553.
- Removed a repeated slider containment loop already covered by the full control
  containment check at the same widths.
- Centralized compiler setup/cache handling and stopped compiling the optional
  manual AX fixture on every test run.

Distinct state-machine, failure/recovery, audio restoration, process cleanup,
permission, and native-rendering regressions remain. Similar-looking assertions
at different layers were retained where they catch different failure modes.

For routine work, run affected groups once. Broaden only after a failure, shared
runtime change, or an explicitly requested release validation. Do not add tests
for a reversible cosmetic change or repeat the whole suite after documentation
or screenshot updates.
