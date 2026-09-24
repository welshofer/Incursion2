# Incursion 2

This is an independent successor project. Work only inside this repository.
Do not edit, move, clean, build into, or change Git state in the sibling
`/Users/welshofer/Developer/incursion` repository; that is the preserved Incursion 1 game.

The active match renderer is `GodotGame` (Godot Forward+ over Metal), launched by
`GodotMatchBridge` from the native SwiftUI lobby. `TankArenaMatchDriver` runs the
Swift simulation at 30 Hz independently of rendering. Keep collision, visibility,
and Game Center authority in that core. The RealityKit and SpriteKit renderers
remain benchmark/migration references, not the normal match path.

Generate with `xcodegen generate`. Build and test the `Incursion2` scheme in
`Incursion2.xcodeproj`, using a dedicated DerivedData directory. Minimum macOS is 15.

Builds bundle the Godot runtime; see `GodotGame/README.md` for setup and protocol.
Run `bash Scripts/verify.sh --derived-data DerivedData/Verification` for routine
validation. It builds/imports assets, runs every standalone Godot regression suite,
both Python test collections and native tests, and retains per-stage logs.
Graphical, signing and two-Mac acceptance remain separate checks.

Do not attach the Incursion 1 Git remote or reuse its app bundle identifier.

Use [implementation-status.md](implementation-status.md) for current outcomes and
remaining acceptance; the dated audit plans retain superseded proposals.
