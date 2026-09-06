# Incursion 2

This is an independent successor project. Work only inside this repository.
Do not edit, move, clean, build into, or change Git state in the sibling
`/Users/welshofer/Developer/incursion` repository; that is the preserved Incursion 1 game.

The active match renderer is `Battlefield3DView` with RealityKit. Keep gameplay
simulation, collision, visibility, and network authority independent from rendering.
The copied SpriteKit renderer and historical docs are migration references.

Generate with `xcodegen generate`. Build and test the `Incursion2` scheme in
`Incursion2.xcodeproj`, using a dedicated DerivedData directory. Minimum macOS is 15.

Do not attach the Incursion 1 Git remote or reuse its app bundle identifier.
