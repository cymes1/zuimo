# Index

Map of the project. Read this first; open only the files you need.
Format: `path`: what it is. Status in brackets when not obvious.

## Specs (design docs, not yet fully implemented)
- `src/main/game_state_machine/game_state_machine_spec.md`: game state machine (`GameState` union, generic `Machine`, hooks enter/tick/exit, transitions, substates, startup args). Draft v0.6, implemented (open question Q13 remains).
- `src/framework/signal_bus/signal_bus_spec.md`: SignalBus (publish/subscribe, `Sig` signals as struct types, comptime signal list, synchronous dispatch, signal-owned data). Draft v0.1.

## Code
- `src/main.zig`: entry point. Window/GL/ImGui setup, game state machine start (`--gamestate=<name>`), main loop, shader compile/load (`loadShaderFileAlloc`), GL error helpers, GLFW key callback.
- `src/main/game_state_machine/game_state_machine.zig`: generic `Machine(S)`, `GameState` union, `GameStateMachine`, `initialGameStateFromArgs`, and the unit tests (`zig build test`).
- `src/main/game_state_machine/states/menu.zig`, `playing.zig`: placeholder game states (`MenuGameState`, `PlayingGameState`) that only log `enter`/`exit`.

## Content (runtime assets, loaded relative to the repo root)
- `content/shader.glsl`: shader with `#vertex` / `#fragment` sections.
- `content/Roboto-Medium.ttf`: ImGui font.

## Build
- `build.zig`, `build.zig.zon`: build script and dependencies (zglfw, zopengl, zgui, ztracy, system_sdk). Zig 0.17.

## Project docs
- `CLAUDE.md`: project rules, terminology, toolchain, build commands.
- `claude/code_review/GENERAL_REVIEW.md`: review rules, growing list (currently Zig naming convention, comments), and the review workflow. Findings go to `claude/code_review/findings/` (git-ignored).
- `claude/INDEX.md`: this index.

## Maintaining this index
- When adding a spec, source file or asset, add one line under the right heading.
- One line per file, no more. Describe what it is, not how it works.
- Mark specs with their status (draft, accepted, implemented).
- Remove or update the line when a file is deleted or superseded.
