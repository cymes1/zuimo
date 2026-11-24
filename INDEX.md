# Index

Map of the project. Read this first; open only the files you need.
Format: `path`: what it is. Status in brackets when not obvious.

## Specs (design docs, not yet fully implemented)
- `src/main/game-state-machine/game-state-machine-spec.md`: game state machine (`GameState` union, generic `Machine`, hooks enter/tick/exit, transitions, substates, startup args). Draft v0.5.
- `src/framework/signal-bus/signal-bus-spec.md`: SignalBus (publish/subscribe, `Sig` signals as struct types, comptime signal list, synchronous dispatch, signal-owned data). Draft v0.1.

## Code
- `src/main.zig`: entry point. Window/GL/ImGui setup, main loop, shader compile/load (`loadShaderFileAlloc`), GL error helpers, GLFW key callback.
- `src/utils/state-machine.zig`: early prototype of a state machine (global `currentState`). Superseded by the game state machine spec.

## Content (runtime assets, loaded relative to the repo root)
- `content/shader.glsl`: shader with `#vertex` / `#fragment` sections.
- `content/Roboto-Medium.ttf`: ImGui font.

## Build
- `build.zig`, `build.zig.zon`: build script and dependencies (zglfw, zopengl, zgui, ztracy, system_sdk). Zig 0.16.0.

## Project docs
- `CLAUDE.md`: project rules, terminology, toolchain, build commands.

## Maintaining this index
- When adding a spec, source file or asset, add one line under the right heading.
- One line per file, no more. Describe what it is, not how it works.
- Mark specs with their status (draft, accepted, implemented).
- Remove or update the line when a file is deleted or superseded.
