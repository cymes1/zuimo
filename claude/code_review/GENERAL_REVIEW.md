# General review rules

Rules to check when reviewing code in the game. This file grows: add a new section per rule set and a line to the checklist at the bottom.
Ignore `src/drop/`. Report violations as `file:line`, with the current name and the expected one.

## 1. Zig naming convention

Source: the Zig style guide (https://ziglang.org/documentation/master/#Style-Guide).

| Thing | Style | Example |
|---|---|---|
| Types (struct, union, enum, error set, opaque) | `PascalCase` | `GameState`, `MenuGameState` |
| Functions returning a type (generics) | `PascalCase` | `Machine(S)` |
| Other functions | `camelCase` | `loadShaderFileAlloc` |
| Variables, constants, parameters | `snake_case` | `window_width` |
| Struct fields, enum values, union tags | `snake_case` | `.main_menu` |
| Error names | `PascalCase` | `error.OutOfMemory` |
| Namespace-like structs (no fields) | `snake_case` | `std.mem` |
| Files with top-level fields (the file *is* a type) | `PascalCase.zig` | `Machine.zig` |
| Other files | `snake_case.zig` | `state_machine.zig` |
| Directories | `snake_case` | `game_state_machine/` |

Extra checks:
- Don't mix styles within one identifier (`Game_state`, `loadShader_file`).
- Acronyms follow the case of the style: `loadHttpRequest`, `HttpClient` (not `loadHTTPRequest`).
- Functions that wrap C APIs may keep the C name only when re-exporting; own code follows the table.
- No type name in a variable name when the type is obvious (`game_state_machine: GameStateMachine` is fine, `game_state_machine_instance` is not).
- Respect the terminology in `CLAUDE.md` (a bare "state" must not name a game state).

The owner chose `snake_case` for files and directories (the game state machine and `signal_bus` were renamed on 2026-11-26). Flag any `kebab-case` name as a violation, but ask before renaming a directory that other files reference.

## 2. Comments

Comments are only for what the code can't say.

- No comments that describe what the code does. If the code needs that, rename or restructure it instead.
- Keep a comment only when it explains why the code exists, or its purpose (a workaround, a non-obvious constraint, a surprising choice).
- No commented-out code. Delete it; git keeps the history.
- Doc comments (`///`, `//!`) follow the same rule: say why or what for, not how.
- Report each violation as `file:line`, and say whether to delete the comment or rewrite it.

## Workflow

The review agent only reports. The implementing agent applies the fixes. The review agent runs again afterwards to verify.

1. **Review (read-only).** The review agent writes its findings to `claude/code_review/findings/<date>-<topic>.md`. It never edits source files.
2. **Fix.** The implementing agent reads the findings file and updates each entry's status as it works:
   - Applies entries with `Auto-apply: yes` without asking.
   - Asks the owner before touching entries with `Auto-apply: ask`.
   - Touches only the listed locations: no refactoring around them.
   - Works from the bottom of each file upward, because line numbers shift as fixes land. If a line no longer matches the quoted text, find it by the text.
   - Follows `GENERAL_REVIEW.md` while fixing, so a fix doesn't add a new violation.
3. **Verify.** The review agent runs again on the diff and checks every entry marked `fixed`. Anything still violating the rules is reopened.

### Findings file format

One entry per finding, in this shape:

```markdown
### N1: <short title>
- Rule: <section of this file, e.g. 2 Comments>
- Location: `path/to/file.zig:101`
- Text: `<the offending line, quoted>`
- Action: <delete | rename X to Y | rewrite to "...">
- Auto-apply: yes | ask
- Status: open | fixed | skipped
```

- IDs: `N` for naming findings, `C` for comment findings, then a number. Add a new letter for each new rule set.
- `Auto-apply: yes` only for mechanical fixes (deleting a comment that restates the code, a rename inside one file). Use `ask` for anything that touches other files, the spec, or needs a decision.
- Findings files are throwaway and are git-ignored.

## Checklist (add new rule sets here)
- [ ] Naming follows the Zig convention (section 1)
- [ ] Comments explain why, never what, and there is no commented-out code (section 2)
