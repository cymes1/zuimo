const std = @import("std");

/// Placeholder game state. Holds no data.
pub const PlayingGameState = struct {
    pub fn enter(self: *PlayingGameState) void {
        _ = self;
        std.log.info("playing: enter", .{});
    }

    // Runs every frame, so it must not log.
    pub fn tick(self: *PlayingGameState) void {
        _ = self;
    }

    pub fn exit(self: *PlayingGameState) void {
        _ = self;
        std.log.info("playing: exit", .{});
    }
};
