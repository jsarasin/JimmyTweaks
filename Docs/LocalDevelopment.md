# Local signing and updates

JTweakz uses one reusable signing identity for local builds. The certificate keeps
its original **Jimmy Tweaks Local Development** name. The bundle identifier,
`JimmyTweaks` executable name, installed path, saved window/menu positions, and
legacy log directory are intentionally unchanged by the rebrand. New build
products are named `JTweakz.app`; the updater installs them over the existing
`/Applications/Jimmy Tweaks.app` copy, avoiding a duplicate installation.

macOS records
an app's designated code requirement when granting privacy access. The previous
ad-hoc signatures identified each executable by its hash, so rebuilding could
invalidate those approvals. A certificate-backed identity and the unchanged
`local.jimmytweaks.app` bundle identifier let macOS recognize successive builds.
See [Apple's explanation of designated requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

## One-time setup

Run from this checkout:

```sh
./Scripts/setup-local-signing.sh
```

This creates **Jimmy Tweaks Local Development**, a ten-year self-signed Code
Signing certificate and private key in your default user keychain (normally
login). It grants user-level trust for Code Signing only and permits
`/usr/bin/codesign` to use the key. macOS may ask you to unlock your keychain or
approve the trust setting. No developer membership is needed. Repeating the
command reuses the identity; an existing certificate that is expired, untrusted,
ambiguous, or missing its private key is reported rather than replaced.

Alternatively, create the same identity in Keychain Access → Certificate
Assistant → Create a Certificate. Use the exact name above, **Self Signed Root**,
**Code Signing**, and override defaults to set a 3,650-day validity period. Save
it to login. If needed, expand the certificate's Trust section and set **Code
Signing** to Always Trust, leaving other policies unchanged.

Back up the certificate **with its private key**: Keychain Access → My
Certificates → select the identity → Export Items → `.p12`. Choose a strong
password and save the encrypted backup outside this repository. Import that
same identity after a reinstall or on another development Mac. Regenerating it,
changing the bundle ID, or switching signing identities can require new privacy
approvals. No private keys or certificate exports belong in Git.

## Daily update

```sh
./Scripts/update-local.sh
# Or build the optimized local configuration:
./Scripts/update-local.sh Release
```

The command builds separately, checks the app and both helpers, stages a copy
beside `/Applications/Jimmy Tweaks.app`, then asks running JTweakz instances
to quit normally. Shutdown has 30 seconds to restore features and finish. A
timeout aborts without force-quitting or replacing the installed app. An update
lock prevents two installers from replacing the same destination concurrently.

Once shutdown finishes, the command retains the previous bundle while replacing
and checking the new one, then opens that exact path through LaunchServices.
Replacement, signature, or launch failures restore the previous app when safe.
If recovery cannot complete, the error gives the retained backup's location;
keep that directory until recovery is complete. A successful update removes the
temporary backup. If you cannot write to Applications, run from a terminal/user
that has access; do not run the whole build as root.

Updates preserve app preferences and data. Normal updates never reset privacy
permissions. They do not use **Reset Permissions and Uninstall Workers**, which
also removes settings and workers.

## First switch from ad-hoc signing

Try a normal update and check Permissions. Existing approvals may need repair
once because the signing identity changed. To explicitly reset just this app's
Input Monitoring and Screen Recording approvals during the update:

```sh
./Scripts/update-local.sh --reset-permissions
```

After installation and verification, while the app is stopped, this runs
`tccutil reset ListenEvent local.jimmytweaks.app` and
`tccutil reset ScreenCapture local.jimmytweaks.app`, then reopens the app. Request
and approve access in Permissions. macOS may require another restart after a
grant. Accessibility is not reset; if that approval also needs repair, remove
and approve only this app in its System Settings panel. Resetting cannot grant
permissions or bypass system consent. macOS may retain visible history entries.

Build a second changed version and update normally. Confirm screen capture and
input observation work without deleting entries or granting again. Check Input
Monitoring separately from Accessibility, which can also supply input access.
Permission persistence is only confirmed after this interactive two-version
check; OS permission policy can still require restarts or renewed consent.

## Build without installing

Xcode’s **⌘B (Build)** builds into its build directory without installing or
launching. **⌘R (Run)** builds and launches that copy without installing it.
There is no post-build install action. Use `Scripts/update-local.sh` for the
Applications copy; rebuilding alone does not update it.

```sh
./Scripts/build.sh
open "build/Development/JTweakz.app"
```

The Xcode target sets `ENABLE_DEBUG_DYLIB = NO` in both configurations. With
Hardened Runtime and the self-signed local certificate (which has no Apple Team
ID), the separate `JimmyTweaks.debug.dylib` generated by Xcode fails library
validation and aborts before app startup. Keeping the application code in the
main executable avoids that dependency while retaining Hardened Runtime. This
disables Xcode’s preview execution support for the target. After changing this
setting in an existing build directory, use **Product → Clean Build Folder**
before rebuilding and replace any previously copied Applications bundle.
See [Apple’s build setting reference](https://developer.apple.com/documentation/xcode/build-settings-reference)
and [library validation rules](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.cs.disable-library-validation).

Both build configurations and Xcode default to the same local certificate.
Command-line builds accept `SIGNING_IDENTITY` as an exact certificate name or
SHA-1 fingerprint; multiple matching identities fail rather than choosing one.
Xcode's `SIGNING_IDENTITY` build setting controls the app and helper signatures.
For example, to explicitly use an existing Apple Development identity:

```sh
SIGNING_IDENTITY='Apple Development: Your Name (TEAMID)' ./Scripts/build.sh
xcodebuild -project JTweakz.xcodeproj -scheme JTweakz \
  SIGNING_IDENTITY='Apple Development: Your Name (TEAMID)' build
```

Disposable compile-only builds can explicitly use `SIGNING_IDENTITY=-` (or the
same Xcode build setting). Those builds warn that approvals may not persist, and
the local updater refuses to install them. Distribution uses its explicitly
configured Developer ID identity and notarization flow. Local signing does not
enable launch-at-login or closed-lid support, which retain their existing
Developer ID requirements.

## Checks

```sh
./Scripts/test-local-update.sh
```

These checks exercise real temporary filesystem replacement and rollback, with
injected signing/process/TCC operations. They never install an app or reset
permissions. Certificate-backed rebuild checks additionally require the local
identity; run `./Scripts/check-local-signing.sh` after setup. They build two tiny
app fixtures with different code, sign the app and helpers, and verify each
version against the other's designated requirement without touching TCC.
