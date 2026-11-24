# zuimo

Personal Zig playground: a game built for graphics/UI experiments. Refer to it as "the game", not "the app". The owner is learning Zig, so prefer clear, idiomatic code over clever code.

## Index
- `INDEX.md` lists what exists where (specs, code, assets). Read it first instead of exploring. When adding a spec or file, add a line to it.

## Ignored paths
- Ignore everything in `src/drop/` (don't read, search, list, or summarize it) unless the user explicitly links a file from there.

## Terminology
- The program is "the game", not "the app".
- A state of the game state machine is a "game state" (types: `GameState`, `MenuGameState`, ...). Don't use a bare "state" for it, since that word is used in many other places.

## Toolchain
- Zig **0.16.0** (`minimum_zig_version = "0.16.0"`). Use 0.16 APIs (e.g. `std.process.Init` main, `std.Io.Dir`/`std.Io.File` with an explicit `io`, `callconv(.c)`).

## Dependencies (zig-gamedev)
- `zglfw`: windowing and input
- `zopengl`: OpenGL bindings (core profile 4.0)
- `zgui`: Dear ImGui (GLFW + OpenGL3 backend, with ImPlot)
- `ztracy`: Tracy profiler (enabled)
- `system_sdk`: Linux system libraries

## Build & run
- `zig build`: builds `zig-out/bin/Zuimo` and copies `content/` to `zig-out/bin/content/`
- `zig build run`: builds and runs
- Run from the repo root. Assets are loaded with paths relative to the working directory (`content/...`).

## Layout
- `src/main.zig`: entry point, window/GL/ImGui setup, main loop, shader loading
- `src/utils/`: utility modules (e.g. `state-machine.zig`)
- `src/framework/`: reserved for framework code (currently empty)
- `content/`: runtime assets (`shader.glsl` with `#vertex` / `#fragment` sections, `Roboto-Medium.ttf`)
