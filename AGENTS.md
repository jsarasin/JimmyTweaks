# JTweakz instructions

## Deployment convention

When the user asks to **deploy** JTweakz, prepare a current signed build and complete this workflow:

1. Terminate the currently running JTweakz instance(s).
2. Replace the installed app in Applications with the new version.
3. Launch the newly installed version and verify it is running from that exact path.

The installed destination is `/Applications/Jimmy Tweaks.app`. The user sometimes writes `/Applications/JimmyTweaks.app`; they confirmed that the existing app with the space is the copy to replace.

A deploy request authorizes the entire workflow. Do not stop after building or ask again for permission to quit, replace, or launch. Use the reusable local signing identity and the existing `Scripts/update-local.sh` / `Scripts/LocalUpdater.swift` workflow, which quits normally and supports rollback. Preserve preferences and privacy approvals; do not reset permissions unless explicitly requested.

## Brand and compatibility

The project, Xcode scheme, and new build products are named **JTweakz**. Draw the final Z mirrored in visual wordmarks; use ordinary `JTweakz` for searchable text and filenames. Retain `local.jimmytweaks.app`, the existing executable/signing identity, preferences, and log paths for compatibility. Deployment continues to replace `/Applications/Jimmy Tweaks.app` under the convention above; do not create a second installed copy during the rename.
