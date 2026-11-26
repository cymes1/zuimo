const std = @import("std");

/// Placeholder game state. Holds no data.
pub const MenuGameState = struct {
    pub fn enter(self: *MenuGameState) void {
        _ = self;
        std.log.info("menu: enter", .{});
    }

    // Runs every frame, so it must not log.
    pub fn tick(self: *MenuGameState) void {
        _ = self;
    }

    pub fn exit(self: *MenuGameState) void {
        _ = self;
        std.log.info("menu: exit", .{});
    }
};
