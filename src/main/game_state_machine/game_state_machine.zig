//! Game state machine. See game_state_machine_spec.md.

const std = @import("std");
const MenuGameState = @import("states/menu.zig").MenuGameState;
const PlayingGameState = @import("states/playing.zig").PlayingGameState;

pub const GameState = union(enum) {
    menu: MenuGameState,
    playing: PlayingGameState,
};

pub const GameStateMachine = Machine(GameState);

/// Lifecycle: `var m: Machine(S) = .{};` (empty, not initialized), `m.init()`,
/// use it, `m.deinit()`. A machine must not be moved while it has a current
/// game state, because the game state's `self` points into the machine.
pub fn Machine(comptime S: type) type {
    comptime validateHooks(S);

    return struct {
        const Self = @This();
        const Request = union(enum) { transition: S, clear };

        /// `null` means the machine is empty.
        current: ?S = null,
        /// One slot, shared by transitions and clears. The first request wins.
        pending: ?Request = null,
        initialized: bool = false,

        pub fn init(self: *Self) void {
            std.debug.assert(!self.initialized);
            self.initialized = true;
        }

        /// Exits the current game state (if any) and leaves the machine empty
        /// and not initialized. A pending request is discarded.
        pub fn deinit(self: *Self) void {
            std.debug.assert(self.initialized);
            if (self.current) |*game_state| exitGameState(game_state);
            self.current = null;
            self.pending = null;
            self.initialized = false;
        }

        pub fn tick(self: *Self) void {
            std.debug.assert(self.initialized);
            if (self.current) |*game_state| tickGameState(game_state);
            self.applyPending();
        }

        /// Stores a pending transition. It is applied at the end of `tick`.
        pub fn requestTransition(self: *Self, next: S) void {
            std.debug.assert(self.initialized);
            self.storeRequest(.{ .transition = next });
        }

        pub fn requestClear(self: *Self) void {
            std.debug.assert(self.initialized);
            self.storeRequest(.clear);
        }

        fn storeRequest(self: *Self, request: Request) void {
            if (self.pending != null) {
                std.log.warn("{s} request discarded: another request is already pending", .{@tagName(request)});
                return;
            }
            self.pending = request;
        }

        fn applyPending(self: *Self) void {
            const request = self.pending orelse return;
            // Cleared before any hook runs, so `exit` and `enter` can make a
            // new request. It then waits for the end of the next `tick`.
            self.pending = null;

            switch (request) {
                .transition => |next| {
                    if (self.current) |current| {
                        const tag = std.meta.activeTag(current);
                        if (tag == std.meta.activeTag(next)) {
                            std.log.warn("transition to {s} ignored: it is already the current game state", .{@tagName(tag)});
                            return;
                        }
                    }
                    self.replaceCurrent(next);
                },
                .clear => {
                    if (self.current == null) {
                        std.log.warn("clear ignored: the machine is already empty", .{});
                        return;
                    }
                    self.replaceCurrent(null);
                },
            }
        }

        fn replaceCurrent(self: *Self, next: ?S) void {
            if (self.current) |*game_state| exitGameState(game_state);
            self.current = next;
            if (self.current) |*game_state| enterGameState(game_state);
        }
    };
}

// `inline else` makes `v` the active variant's struct. A plain `else` would
// capture the whole union instead.
fn enterGameState(game_state: anytype) void {
    switch (game_state.*) {
        inline else => |*v| v.enter(),
    }
}

fn tickGameState(game_state: anytype) void {
    switch (game_state.*) {
        inline else => |*v| v.tick(),
    }
}

fn exitGameState(game_state: anytype) void {
    switch (game_state.*) {
        inline else => |*v| v.exit(),
    }
}

fn validateHooks(comptime S: type) void {
    const info = @typeInfo(S);
    if (info != .@"union" or info.@"union".tag_type == null) {
        @compileError("Machine expects a tagged union, got " ++ @typeName(S));
    }

    for (info.@"union".field_types) |game_state_type| {
        for ([_][]const u8{ "enter", "tick", "exit" }) |hook| {
            if (!@hasDecl(game_state_type, hook)) {
                @compileError(@typeName(game_state_type) ++ " must declare `pub fn " ++ hook ++ "(self: *" ++ @typeName(game_state_type) ++ ") void`");
            }
            if (@TypeOf(@field(game_state_type, hook)) != fn (*game_state_type) void) {
                @compileError(@typeName(game_state_type) ++ "." ++ hook ++ " must have the signature `fn (self: *" ++ @typeName(game_state_type) ++ ") void`");
            }
        }
    }
}

pub const InitialGameStateError = error{ UnknownGameState, DuplicateGameState };

const game_state_arg = "--gamestate=";

/// Looks for `--gamestate=<name>` in `args` and ignores every other argument.
/// Returns that game state built as `.{}`, or `null` if the argument is absent.
pub fn initialGameStateFromArgs(args: []const [:0]const u8) InitialGameStateError!?GameState {
    var name: ?[]const u8 = null;
    for (args) |arg| {
        if (!std.mem.startsWith(u8, arg, game_state_arg)) continue;
        if (name != null) {
            std.debug.print("{s} given more than once\n", .{game_state_arg});
            return error.DuplicateGameState;
        }
        name = arg[game_state_arg.len..];
    }

    const wanted = name orelse return null;
    const field_names = @typeInfo(GameState).@"union".field_names;
    inline for (field_names) |field_name| {
        if (std.mem.eql(u8, wanted, field_name)) {
            return @unionInit(GameState, field_name, .{});
        }
    }

    std.debug.print("Unknown game state '{s}'. Valid game states:", .{wanted});
    inline for (field_names) |field_name| std.debug.print(" {s}", .{field_name});
    std.debug.print("\n", .{});
    return error.UnknownGameState;
}

// Hooks take no parameters, so test game states report to this global log.
var test_log: [64][]const u8 = undefined;
var test_log_len: usize = 0;

fn record(entry: []const u8) void {
    test_log[test_log_len] = entry;
    test_log_len += 1;
}

fn expectLog(expected: []const []const u8) !void {
    try std.testing.expectEqualDeep(expected, test_log[0..test_log_len]);
}

fn RecordingGameState(comptime name: []const u8) type {
    return struct {
        const Self = @This();

        pub fn enter(self: *Self) void {
            _ = self;
            record(name ++ ".enter");
        }

        pub fn tick(self: *Self) void {
            _ = self;
            record(name ++ ".tick");
        }

        pub fn exit(self: *Self) void {
            _ = self;
            record(name ++ ".exit");
        }
    };
}

const EnterRequester = struct {
    pub fn enter(self: *EnterRequester) void {
        _ = self;
        record("er.enter");
        test_machine.requestTransition(.{ .c = .{} });
    }

    pub fn tick(self: *EnterRequester) void {
        _ = self;
        record("er.tick");
    }

    pub fn exit(self: *EnterRequester) void {
        _ = self;
        record("er.exit");
    }
};

const ExitRequester = struct {
    pub fn enter(self: *ExitRequester) void {
        _ = self;
        record("xr.enter");
    }

    pub fn tick(self: *ExitRequester) void {
        _ = self;
        record("xr.tick");
    }

    pub fn exit(self: *ExitRequester) void {
        _ = self;
        record("xr.exit");
        test_machine.requestTransition(.{ .a = .{} });
    }
};

const SubGameState = union(enum) {
    x: RecordingGameState("x"),
    y: RecordingGameState("y"),
};

/// A game state that owns a machine for its substates (spec rules 16 to 20).
const ParentGameState = struct {
    sub_machine: Machine(SubGameState) = .{},

    pub fn enter(self: *ParentGameState) void {
        record("p.enter");
        self.sub_machine.init();
        self.sub_machine.requestTransition(.{ .x = .{} });
    }

    pub fn tick(self: *ParentGameState) void {
        record("p.tick");
        self.sub_machine.tick();
    }

    pub fn exit(self: *ParentGameState) void {
        self.sub_machine.deinit();
        record("p.exit");
    }
};

const TestGameState = union(enum) {
    a: RecordingGameState("a"),
    b: RecordingGameState("b"),
    c: RecordingGameState("c"),
    enter_requester: EnterRequester,
    exit_requester: ExitRequester,
    parent: ParentGameState,
};

const TestMachine = Machine(TestGameState);

// Game states with requests in their hooks reach the machine through this.
var test_machine: *TestMachine = undefined;

fn startTestMachine(m: *TestMachine) void {
    test_log_len = 0;
    test_machine = m;
    m.init();
}

test "init leaves the machine empty and runs no hooks" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    try expectLog(&.{});
}

test "an empty machine runs no hooks on tick" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.tick();
    m.tick();
    try expectLog(&.{});
}

test "an empty machine can enter a game state with a request" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .a = .{} });
    m.tick();
    try expectLog(&.{"a.enter"});
}

test "a request does not take effect before the end of tick" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .a = .{} });
    try expectLog(&.{});
    m.tick();

    m.requestTransition(.{ .b = .{} });
    try expectLog(&.{"a.enter"});
    m.tick();
    // The old game state ticks first, then exit -> enter.
    try expectLog(&.{ "a.enter", "a.tick", "a.exit", "b.enter" });
}

test "the first request in a frame wins" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .a = .{} });
    m.requestTransition(.{ .b = .{} });
    m.requestClear();
    m.tick();
    try expectLog(&.{"a.enter"});

    m.requestClear();
    m.requestTransition(.{ .b = .{} });
    m.tick();
    try expectLog(&.{ "a.enter", "a.tick", "a.exit" });
}

test "a transition to the current game state is ignored" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .a = .{} });
    m.tick();
    m.requestTransition(.{ .a = .{} });
    m.tick();
    try expectLog(&.{ "a.enter", "a.tick" });
}

test "a clear on an empty machine is ignored" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestClear();
    m.tick();
    try expectLog(&.{});
}

test "requestClear exits the current game state and leaves the machine empty" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .a = .{} });
    m.tick();
    m.requestClear();
    m.tick();
    try expectLog(&.{ "a.enter", "a.tick", "a.exit" });

    // Not ignored as "same game state", so the machine really was empty.
    m.requestTransition(.{ .a = .{} });
    m.tick();
    try expectLog(&.{ "a.enter", "a.tick", "a.exit", "a.enter" });
}

test "a request made in enter is applied at the end of the next tick" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .enter_requester = .{} });
    m.tick();
    try expectLog(&.{"er.enter"});

    // The new game state ticks once before its request is applied.
    m.tick();
    try expectLog(&.{ "er.enter", "er.tick", "er.exit", "c.enter" });
}

test "a request made in exit is applied at the end of the next tick" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .exit_requester = .{} });
    m.tick();
    m.requestTransition(.{ .b = .{} });
    m.tick();
    try expectLog(&.{ "xr.enter", "xr.tick", "xr.exit", "b.enter" });

    m.tick();
    try expectLog(&.{ "xr.enter", "xr.tick", "xr.exit", "b.enter", "b.tick", "b.exit", "a.enter" });
}

test "requesting the incoming game state from exit does not restart it" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .exit_requester = .{} });
    m.tick();
    m.requestTransition(.{ .a = .{} });
    m.tick();
    m.tick();
    m.tick();
    try expectLog(&.{ "xr.enter", "xr.tick", "xr.exit", "a.enter", "a.tick", "a.tick" });
}

test "deinit exits the current game state" {
    var m: TestMachine = .{};
    startTestMachine(&m);

    m.requestTransition(.{ .a = .{} });
    m.tick();
    m.deinit();
    try expectLog(&.{ "a.enter", "a.exit" });
}

test "deinit discards a pending request" {
    var m: TestMachine = .{};
    startTestMachine(&m);

    m.requestTransition(.{ .a = .{} });
    m.tick();
    m.requestTransition(.{ .b = .{} });
    m.deinit();
    try expectLog(&.{ "a.enter", "a.exit" });

    // Nothing is left over when the machine is initialized again.
    m.init();
    m.tick();
    try expectLog(&.{ "a.enter", "a.exit" });
    m.deinit();
}

test "deinit discards a request made by the last exit" {
    var m: TestMachine = .{};
    startTestMachine(&m);

    m.requestTransition(.{ .exit_requester = .{} });
    m.tick();
    m.deinit();
    try expectLog(&.{ "xr.enter", "xr.exit" });

    m.init();
    m.tick();
    try expectLog(&.{ "xr.enter", "xr.exit" });
    m.deinit();
}

test "a parent drives the machine of its substates" {
    var m: TestMachine = .{};
    startTestMachine(&m);
    defer m.deinit();

    m.requestTransition(.{ .parent = .{} });
    m.tick();
    m.tick();
    m.tick();
    try expectLog(&.{
        "p.enter",
        "p.tick", "x.enter",
        "p.tick", "x.tick",
    });

    // Children exit first.
    m.requestTransition(.{ .a = .{} });
    m.tick();
    try expectLog(&.{
        "p.enter",
        "p.tick", "x.enter",
        "p.tick", "x.tick",
        "p.tick", "x.tick",
        "x.exit", "p.exit", "a.enter",
    });
}

test "initialGameStateFromArgs returns null without the argument" {
    try std.testing.expect((try initialGameStateFromArgs(&.{})) == null);
    try std.testing.expect((try initialGameStateFromArgs(&.{ "zuimo", "--other=1" })) == null);
}

test "initialGameStateFromArgs returns the named game state" {
    const menu = try initialGameStateFromArgs(&.{ "zuimo", "--gamestate=menu" });
    try std.testing.expectEqual(.menu, std.meta.activeTag(menu.?));

    const playing = try initialGameStateFromArgs(&.{ "--gamestate=playing", "--other" });
    try std.testing.expectEqual(.playing, std.meta.activeTag(playing.?));
}

test "initialGameStateFromArgs rejects an unknown or empty name" {
    try std.testing.expectError(error.UnknownGameState, initialGameStateFromArgs(&.{"--gamestate=nope"}));
    try std.testing.expectError(error.UnknownGameState, initialGameStateFromArgs(&.{"--gamestate="}));
}

test "initialGameStateFromArgs rejects a duplicate argument" {
    try std.testing.expectError(error.DuplicateGameState, initialGameStateFromArgs(&.{ "--gamestate=menu", "--gamestate=playing" }));
}
