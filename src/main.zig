const std = @import("std");
const Io = std.Io;

const zgui = @import("zgui");
const glfw = @import("zglfw");
const zopengl = @import("zopengl");
const ztracy = @import("ztracy");
const gl = zopengl.bindings;
const game_state_machine = @import("main/game_state_machine/game_state_machine.zig");
const GameState = game_state_machine.GameState;
const GameStateMachine = game_state_machine.GameStateMachine;

const content_dir = "content/";
const window_title = "zig-gamedev: minimal zgpu glfw opengl3";

pub fn main(init: std.process.Init) !void {
    // Parsed first, so a bad --gamestate stops the game before a window opens.
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    const initial = (try game_state_machine.initialGameStateFromArgs(args)) orelse GameState{ .menu = .{} };

    // ========================

    try glfw.init();
    defer glfw.terminate();

    ztracy.SetThreadName("MainThread");
    // const main_zone = ztracy.ZoneN(@src(), "main");
    // defer main_zone.End();

    const gl_major = 4;
    const gl_minor = 0;
    glfw.windowHint(.context_version_major, gl_major);
    glfw.windowHint(.context_version_minor, gl_minor);
    glfw.windowHint(.opengl_profile, .opengl_core_profile);
    glfw.windowHint(.opengl_forward_compat, true);
    glfw.windowHint(.client_api, .opengl_api);
    glfw.windowHint(.doublebuffer, true);

    const window = try glfw.Window.create(800, 500, window_title, null, null);
    defer window.destroy();
    window.setSizeLimits(400, 400, -1, -1);

    glfw.makeContextCurrent(window);
    glfw.swapInterval(1);
    _ = glfw.setKeyCallback(window, keyCallback);

    try zopengl.loadCoreProfile(glfw.getProcAddress, gl_major, gl_minor);

    const gpa = init.gpa;

    zgui.init(gpa);
    defer zgui.deinit();

    const scale_factor = scale_factor: {
        const scale = window.getContentScale();
        break :scale_factor @max(scale[0], scale[1]);
    };
    _ = zgui.io.addFontFromFile(
        content_dir ++ "Roboto-Medium.ttf",
        std.math.floor(16.0 * scale_factor),
    );

    zgui.getStyle().scaleAllSizes(scale_factor);

    zgui.backend.init(window);
    defer zgui.backend.deinit();

    // =================================

    const vertices = [6]f32{
        -0.5, -0.5,
        0.5,  -0.5,
        0,    0.5,
    };

    const vertex_shader_src =
        \\#version 330 core
        \\
        \\layout(location = 0) in vec4 position;
        \\
        \\void main()
        \\{
        \\  gl_Position = position;
        \\}
    ;
    const fragment_shader_src =
        \\#version 330 core
        \\
        \\layout(location = 0) out vec4 color;
        \\
        \\void main()
        \\{
        \\  color = vec4(1.0, 1.0, 0.0, 1.0);
        \\}
    ;
    _ = vertex_shader_src;
    _ = fragment_shader_src;

    var vao: u32 = undefined;
    gl.genVertexArrays(1, &vao);
    gl.bindVertexArray(vao);

    var buff_id: u32 = undefined;
    gl.genBuffers(1, &buff_id);
    gl.bindBuffer(gl.ARRAY_BUFFER, buff_id);
    gl.bufferData(gl.ARRAY_BUFFER, vertices.len * 4, &vertices, gl.STATIC_DRAW);

    gl.enableVertexAttribArray(0);
    //const a: anyopaque = null;
    gl.vertexAttribPointer(0, 2, gl.FLOAT, gl.FALSE, 2 * 4, null);
    glCheckError();

    const shader = createShader(init.io);
    gl.useProgram(shader);
    defer gl.deleteProgram(shader);

    const location = gl.getUniformLocation(shader, "u_Color");
    std.debug.assert(location != -1);

    // Declared after the GLFW, GL and ImGui setup, so its defer runs before
    // their teardown: game states may need GL objects alive in `exit`.
    var machine: GameStateMachine = .{};
    machine.init();
    defer machine.deinit();
    machine.requestTransition(initial);

    // =================================

    while (!window.shouldClose() and window.getKey(.escape) != .press) {
        glfw.pollEvents();

        machine.tick();

        gl.clearBufferfv(gl.COLOR, 0, &[_]f32{ 0, 0, 0, 1.0 });

        gl.useProgram(shader);
        gl.bindBuffer(gl.ARRAY_BUFFER, buff_id);

        gl.uniform4f(location, 0.2, 0.3, color, 1.0);

        gl.drawArrays(gl.TRIANGLES, 0, 3);
        // glCheckError();

        const fb_size = window.getFramebufferSize();

        zgui.backend.newFrame(@intCast(fb_size[0]), @intCast(fb_size[1]));

        // Set the starting window position and size to custom values
        zgui.setNextWindowPos(.{ .x = 20.0, .y = 20.0, .cond = .first_use_ever });
        zgui.setNextWindowSize(.{ .w = -1.0, .h = -1.0, .cond = .first_use_ever });

        if (zgui.begin("My window", .{})) {
            if (zgui.button("Press me!", .{ .w = 200.0 })) {
                std.debug.print("Button pressed\n", .{});
            }
        }
        zgui.end();

        zgui.backend.draw();

        window.swapBuffers();

        ztracy.FrameMark();
    }
}

var color: f32 = 1.0;

fn keyCallback(window: *glfw.Window, key: glfw.Key, scancode: c_int, action: glfw.Action, mods: glfw.Mods) callconv(.c) void {
    _ = window;
    _ = scancode;
    _ = mods;

    if (key == glfw.Key.e and action == glfw.Action.press) {
        color = color - 0.05;
    }
}

fn compileShader(shader_type: c_uint, source: [*c]const u8) c_uint {
    const c_src = [1][*c]const u8{source};
    const id = gl.createShader(shader_type);
    gl.shaderSource(id, 1, c_src[0..], null);
    gl.compileShader(id);

    var result: i32 = undefined;
    gl.getShaderiv(id, gl.COMPILE_STATUS, &result);
    if (result == gl.FALSE) {
        var length: c_int = undefined;
        gl.getShaderiv(id, gl.INFO_LOG_LENGTH, &length);

        const allocator = std.heap.page_allocator;
        const message = allocator.alloc(u8, @intCast(length)) catch return 0;
        defer allocator.free(message);
        const c_message: [*c]u8 = message.ptr;
        gl.getShaderInfoLog(id, length, &length, c_message);

        if (shader_type == gl.VERTEX_SHADER) {
            std.debug.print("Vertex shader error\n", .{});
        } else if (shader_type == gl.FRAGMENT_SHADER) {
            std.debug.print("Fragment shader error\n", .{});
        } else {
            std.debug.print("Unknown shader error\n", .{});
        }

        std.debug.print("Log length: {d}\n", .{length});
        std.debug.print("Error message: {s}\n", .{message});
        gl.deleteShader(id);
    }

    return id;
}

fn createShader(io: Io) c_uint {
    const allocator = std.heap.page_allocator;
    const shader_src = loadShaderFileAlloc(io, allocator) catch return 0;
    defer allocator.free(shader_src);

    // find #vertex
    var vertex_shader_start_idx: usize = 0;
    std.debug.print("\n", .{});
    for (0..shader_src.len) |i| {
        const vertex_header = "#vertex\n";
        const i_end = i + vertex_header.len;
        const curr_slice = shader_src[i..i_end];
        if (std.mem.eql(u8, vertex_header, curr_slice)) {
            vertex_shader_start_idx = i_end;
            break;
        }
    }

    // find #fragment
    var vertex_shader_end_idx: usize = 0;
    var fragment_shader_start_idx: usize = 0;
    for (vertex_shader_start_idx..shader_src.len) |i| {
        const fragment_header = "#fragment\n";
        const i_end = i + fragment_header.len;
        const curr_slice = shader_src[i..i_end];
        if (std.mem.eql(u8, fragment_header, curr_slice)) {
            vertex_shader_end_idx = i;
            fragment_shader_start_idx = i_end;
            break;
        }
    }

    const vertex_shader = shader_src[vertex_shader_start_idx..vertex_shader_end_idx];
    const fragment_shader = shader_src[fragment_shader_start_idx..];

    const vertex_shader_memory = allocator.alloc(u8, vertex_shader.len) catch return 0;
    defer allocator.free(vertex_shader_memory);
    std.mem.copyForwards(u8, vertex_shader_memory, vertex_shader);

    const fragment_shader_memory = allocator.alloc(u8, fragment_shader.len) catch return 0;
    defer allocator.free(fragment_shader_memory);
    std.mem.copyForwards(u8, fragment_shader_memory, fragment_shader);

    const c_vertex: [*c]const u8 = vertex_shader_memory.ptr;
    const c_fragment: [*c]const u8 = fragment_shader_memory.ptr;

    const program = gl.createProgram();
    const vertex = compileShader(gl.VERTEX_SHADER, c_vertex);
    const fragment = compileShader(gl.FRAGMENT_SHADER, c_fragment);

    gl.attachShader(program, vertex);
    gl.attachShader(program, fragment);
    gl.linkProgram(program);
    gl.validateProgram(program);

    gl.deleteShader(vertex);
    gl.deleteShader(fragment);

    return program;
}

fn glClearError() void {
    while (true) {
        const err = gl.getError();
        if (err != gl.NO_ERROR)
            return;
    }
}

fn glCheckError() void {
    while (true) {
        const err = gl.getError();
        if (err == gl.NO_ERROR)
            return;

        std.debug.print("{d}\n", .{err});
    }
}

fn loadShaderFileAlloc(io: Io, allocator: std.mem.Allocator) ZuimoError![]u8 {
    const file = Io.Dir.cwd().openFile(io, "content/shader.glsl", .{}) catch return error.Unknown;
    // const file = Io.Dir.cwd().openFile(io, "content/test", .{}) catch return;
    defer file.close(io);

    const buf: [4]u8 = undefined; // smaller buffer causes an error
    var reader = Io.File.reader(file, io, @constCast(buf[0..]));

    const size = reader.getSize() catch 0;
    const file_contents = allocator.alloc(u8, size) catch return error.Unknown;

    reader.interface.readSliceAll(file_contents) catch return error.Unknown;
    return file_contents;
}

const ZuimoError = error{
    Unknown,
};
