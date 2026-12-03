# JTweakz

A little mad. A little magic.

JTweakz is a playful little laboratory for making your Mac feel like you. Curious
inventor energy meets a gentler, more balanced daily habitat: useful tools, a
small spark of mischief, and room to breathe.

## Name

Use **JTweakz** in text, accessibility labels, system menus, filenames, and build
tools. The visual wordmark is **JTweak** followed by a horizontally mirrored
uppercase **Z**, drawn directly in AppKit. Do not substitute a Unicode character
from another alphabet. The flask carries the same mirrored Z.

## Visual language

- Deep ink and electric violet suggest a slightly eccentric inventor's bench.
- Potion green bubbles and warm cream keep it friendly and alive.
- Lab glassware, an orbital line, a tiny spark, and a quiet graph-paper grid
  give the app personality without moving or distracting from controls.
- Rounded cards and native controls keep the interface familiar. Light and dark
  appearances retain readable semantic text and a contrasting violet accent.

The sidebar wordmark and General welcome panel introduce the theme. About
repeats it. Feature names, permission requests, recovery steps, and destructive
actions stay literal so their meaning remains clear.

## Artwork

`Sources/App/BrandIcon.swift` is the source for the wordmark, app icon, template
menu-bar flask, and welcome panel. `Scripts/build.sh` compiles it alongside
`Scripts/make-icon.swift` and exports the PNG and ICNS into the build directory.
The checked-in `Resources/AppIcon.png` and `Resources/AppIcon.icns` provide the
same artwork to Xcode. To refresh those exports after editing the source:

```sh
xcrun swiftc -parse-as-library -module-cache-path build/ModuleCache \
  Scripts/make-icon.swift Sources/App/BrandIcon.swift -o build/MakeIcon
build/MakeIcon build/AppIcon.iconset build/AppIcon.png --brand
cp build/AppIcon.png Resources/AppIcon.png
cp build/AppIcon.icns Resources/AppIcon.icns
```

## Existing installations

The rebrand preserves the existing `local.jimmytweaks.app` bundle identifier,
`JimmyTweaks` executable, local signing certificate, preferences, stored data,
log filenames/directory, and window/menu autosave keys. Historical release and
validation records retain the name used at the time. New products and the Xcode
project/scheme are `JTweakz`; local deployment continues replacing the existing
`/Applications/Jimmy Tweaks.app` as documented in `AGENTS.md`. The checkout
directory can retain its existing name without affecting the product.
