# Signal Bus Spec (draft v0.1)

## Context
- Purpose: let separate parts of the game talk to each other without knowing about each other. A publisher announces that something happened (a **signal**, optionally with data), and every listener subscribed to that signal is notified.
- The bus lives in `src/framework/` and is **game agnostic**: it imports no game code. Signals are game specific and live in game code.
- Example: the player clicks a button. The button publishes `SigGameStart`. `GameStateMachine` listens to `SigGameStart` and moves the game to the next game state. The button and the state machine never reference each other.

## Terms
- **Signal**: the message. A struct type, e.g. `SigGameStart`. The type itself is the signal's category.
- **Publisher**: code that creates a signal value, fills it with data and passes it to the bus.
- **Listener**: code that subscribes to a signal type and is notified when one is published.
- **Handler**: the function a listener passes to `subscribe`. The bus calls it for each published signal of that type.
- **Family**: a namespace that groups related signals (e.g. `audio`, `graphics`). See Signals.

## Signals
1. **A signal is a struct type.** The type is the category: a listener subscribes to a type, and receives only signals of that type. A signal with no data is an empty struct.
2. **Naming:** signal types are named `Sig<Something>` (e.g. `SigGameStart`, `SigVolumeChanged`). This is a convention only; the bus does not check it.
3. **Families are namespaces** (a file or a struct), e.g. `audio.SigVolumeChanged`. The bus knows nothing about families. They exist so that "find usages" on a family returns a short list instead of hundreds of hits.
4. **Optional `deinit`:** a signal may declare `pub fn deinit(self: *SigX) void`. See Ownership.

## Bus
5. **Generic bus, game-specific use.** The bus is written once as `fn SignalBus(comptime signals: anytype) type`, where `signals` is a tuple of signal types. The game declares its list once, e.g. `pub const GameSignalBus = SignalBus(.{ SigGameStart, SigVolumeChanged });`.
6. **The list is checked at compile time.** Subscribing, unsubscribing or publishing a signal type that is not in the list is a compile error.
7. **No hidden global inside the module.** A bus is a struct value. Each instance owns its own listener lists, so listeners subscribed on one instance never hear what is published on another. Instances of the same bus type share the signal list. Different lists give different types.
8. **Memory:** `init(allocator: std.mem.Allocator)` takes an allocator and `deinit()` frees all listener lists. Listener lists are growable. `deinit` does not call anything on listeners. Using the bus (`subscribe`, `unsubscribe`, `unsubscribeAll`, `publish`) during or after `deinit` is a programmer error: `deinit` sets a flag at its start, and those calls assert while it is set (debug builds).
9. **Single-threaded only.** All calls on a bus must come from one thread. The bus has no locks.

## Public API
11. `subscribe(comptime Signal: type, ctx: *T, comptime handler: fn (*T, *const Signal) void) !void`
    - Adds a listener. Can fail with `error.OutOfMemory`.
    - `ctx` is a pointer to any type `T`. The bus stores it type erased and a generated wrapper casts it back, so the listener never writes `anyopaque` or a cast.
    - Subscribing the same `(ctx, handler)` pair twice to the same signal is a programmer error and asserts.
12. `unsubscribe(comptime Signal: type, ctx: *T, comptime handler: ...) void`
    - Removes the entry that matches the `(ctx, handler)` pair for that signal.
    - Unsubscribing a pair that is not subscribed is a programmer error and asserts (debug builds). `unsubscribeAll` is the call that is safe when nothing is subscribed.
13. `unsubscribeAll(ctx: *T) void`
    - Removes every subscription that uses `ctx`, across all signals. Intended for a listener's `deinit`.
14. `publish(signal: anytype) void`
    - Takes the signal **by value**, e.g. `bus.publish(SigVolumeChanged{ .volume = 0.5 })` or `bus.publish(SigGameStart{})`. The type of `signal` must be in the list.
    - Cannot fail. Publishing a signal nobody listens to does nothing.

## Handlers
15. **A handler has the form `fn (self: *T, signal: *const SigX) void`.** The signal is read only.
16. **Handlers return `void`.** A handler handles its own errors (log, panic, or store the error). `publish` never fails and never sees a listener's error.
17. **A handler must not keep pointers into the signal.** The signal's data is valid only until the handler returns. A listener that needs it later copies it.

## Dispatch
18. **Dispatch is synchronous.** `publish` calls every listener of that signal type before it returns, on the publisher's thread.
19. **Order:** listeners are called in subscription order. Nothing may rely on this order.
20. **Nested publish is allowed.** A handler may call `publish` (same or different signal). The inner `publish` runs all its listeners immediately, then the outer dispatch continues. Nesting deeper than 32 levels asserts in debug builds.
21. **Subscribing during dispatch:** a listener added while a signal is being dispatched is not called for any signal that was already being dispatched at the time. It hears later publishes only.
22. **Unsubscribing during dispatch:** takes effect immediately. A listener removed mid-dispatch is not called, even if the bus had not reached it yet (its context may already be destroyed). Removed entries are only marked while any dispatch is running and are compacted when the outermost dispatch finishes.

## Ownership
23. **A signal owns its data.** Publishing transfers ownership of the payload from the publisher to the signal. The publisher must not use that memory after `publish`. A publisher that wants to keep the data gives the signal a copy.
24. **Cleanup:** after all listeners have been called, the bus calls the signal's `deinit` if it declares one. A signal with owned memory frees it there, using whatever it carries for that (e.g. an allocator field). A signal without `deinit` is plain data and the bus does nothing.
25. **Nested publishes clean up their own signal** when their own dispatch ends, not when the outermost one does.
26. **Debug poison:** in debug builds, after `deinit`, the bus overwrites the signal with `undefined`, so a leftover pointer fails loudly instead of silently reading freed memory.
27. **No compile-time check on signal fields.** Respecting these rules is a convention.

## Diagnostics
28. **`LogAllEvents` flag.** When enabled, each `publish` logs through `std.log.debug` the signal type name (`@typeName`) and the number of listeners reached, and logs a `std.log.warn` when there were none. When disabled it has no effect and no cost. This flag does not exist in the project yet. It is assumed to be added as a build option, and it is not tied to debug builds.

## Usage example
```zig
// Game code (not in the framework)
pub const SigGameStart = struct {};
pub const GameSignalBus = SignalBus(.{SigGameStart});

// GameStateMachine, when it starts listening
try bus.subscribe(SigGameStart, &machine, GameStateMachine.onGameStart);

pub fn onGameStart(self: *GameStateMachine, signal: *const SigGameStart) void {
    _ = signal;
    self.requestTransition(.{ .playing = .{} });
}

// The button, when clicked
bus.publish(SigGameStart{});

// GameStateMachine, when it stops listening
bus.unsubscribeAll(&machine);
```

## Not decided
- How the `LogAllEvents` flag reaches the bus. Candidates: a config parameter on `SignalBus` fed from a build option, the bus importing the build options itself, or a constant in the bus source.
