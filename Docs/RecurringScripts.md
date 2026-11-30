# Recurring Scripts

Recurring Scripts runs local executable scripts and programs while Jimmy Tweaks is open. It is separate from Recurring HTTP and starts disabled, with no sample jobs. Closing Settings or the Script Editor leaves scheduling active.

## Configure a script

Enable the activity and choose **Add Script**. A separate, resizable Script Editor holds the name, program, arguments, working directory, shell, output destination, schedule, and optional timeout. **Edit…** or selecting a saved script reopens it. Closing the editor retains its draft for the current session. Switching scripts offers Save, Discard, or Cancel when there are unsaved changes.

The program field accepts an executable selected with **Browse…**, an absolute or relative executable path, or a bare program name. Relative executable paths resolve against the configured working directory (PWD), which defaults to your home directory. `~` expands in executable, directory, shell, and output paths. Scripts require an executable bit and a shebang. Applications selected as `.app` directories are not command-line executables; select their executable if appropriate.

Bare program names are resolved using the account's login shell PATH at run time, including tools installed through Homebrew when your login configuration puts them in PATH. PATH discovery runs asynchronously and fails with an inspectable error if shell startup fails or takes more than five seconds. Login shell startup configuration is evaluated during discovery.

**Arguments** is one text field interpreted with shell syntax. Quotes, environment variables, wildcards, pipelines, command substitution, and redirection work. The executable itself is quoted independently, so spaces and apostrophes in a selected filename do not change command syntax. Redirection in Arguments can send output elsewhere instead of the selected output destination. The execution shell defaults to `/bin/zsh`; choose `/bin/bash`, `/bin/sh`, or an absolute custom executable supporting `-c`. PATH still comes from the account's login shell. Processes inherit the app environment with PATH and PWD set explicitly; they receive EOF on stdin and have no interactive terminal.

**Save** validates and persists the configuration. **Run Once** saves and runs it without changing the next scheduled time. The activity must be enabled and new runs must not be paused. An optional positive timeout in seconds starts when the program's shell launches; it is off by default. Commands execute as the current user without administrator escalation.

## Schedules and active runs

Scheduling matches Recurring HTTP: Manual Only; preset intervals of 5 or 30 minutes, 1 or 6 hours, or 24 hours; custom whole-minute intervals from 1 to 525,600; or a daily local 24-hour time. New scripts default to Manual Only. Scheduled jobs need their individual enable switch. Duplicating a script disables its scheduled execution.

The first interval run occurs after the interval. Each script has at most one active run, including cancellation cleanup; different scripts can run independently. A scheduled occurrence that arrives while its script is busy is skipped. Missed runs are skipped after wake, resume, or relaunch. Daily runs occur once per local date, using the first repeated time at fall-back and advancing to the next valid time at spring-forward. Clock and time-zone changes recalculate future runs.

Suspend All, sleep, an inactive user session, and disabling the activity or an individual script pause new runs while active commands may finish. Editing an active script affects later runs. **Cancel Run**, **Remove**, **Reset**, timeout, and Quit stop affected commands. Cancellation signals the invocation's process group, escalates to forced termination after two seconds, and waits for cleanup before considering the run finished or allowing application termination. Background/daemon operation and deliberately detached children are unsupported; do not use scripts to start detached services. Normal background children remaining when the foreground shell exits are also stopped.

## Output and local data

**Internal Log** captures stdout and stderr together, retaining the latest 100 runs and at most 64 KiB of output per run. A truncation marker identifies larger output; excess bytes are still drained so commands do not block. Output is selectable inert text, never HTML or a terminal emulator.

**Append to File** preserves existing content and appends stdout/stderr. A missing file is created if its parent directory exists. The destination must be a regular file and must be openable before the command starts. Write errors stop the command and appear in history. The activity retains run status and an **Open Output File** link instead of a second output copy. There is no app-managed rotation or size limit on external output files.

Every run records its original name, start time, duration, exit code or signal, and outcome, including launch errors, cancellation, timeout, and output errors. Persisted unfinished runs appear as Interrupted after relaunch. Clear History removes records and internal output; a currently active run adds its result again when it finishes.

Definitions and history persist in `~/Library/Application Support/<bundle identifier>/RecurringScripts/state.json`, with owner-only directory/file permissions (0700/0600). Data is local and unencrypted, so arguments and output may contain private information. Saved content is excluded from Settings search and general diagnostic logs. Stored state is capped at 32 MiB; unreadable state prevents scheduling until an explicit reset replaces it.

Reset stops scripts, clears definitions/history, and disables the activity. Fresh-install cleanup removes this app-owned storage. Neither action deletes user-selected external output files. The feature registers no worker, daemon, or separate login item.

## Verification

`Scripts/test.sh` includes isolated script storage, controller tests with injected runners/clocks, real local executable fixtures, process-group cancellation, output bounds, append preservation, timeout, and native editor checks. Tests never execute saved user jobs or read the user's login shell configuration.
