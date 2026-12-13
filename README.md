# SkipoSW

Application Builder & Composition Engine (`Skipo`) for Swift / iOS in the **ULTRST Armada** ecosystem.

## Responsibilities
- Composes `KloksSW` services and `FloksSW` UI planes (`auth`, `workspaces`, `main`, `settings`)
- Capability resolution & `.skipo` manifest contracts (`SkipoManifest`)
- Composition drift verification (`SkipoComposer.verifyDrift()`)

## Layering
`GutSW` -> `KrnlSW` -> `FrnlSW` -> `KloksSW` -> `FloksSW` -> `SkipoSW`.

## Build & Test
```bash
swift test
```
