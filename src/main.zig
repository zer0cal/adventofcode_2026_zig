const std = @import("std");
const day1 = @import("day01.zig");

const Io = std.Io;

pub fn main(init: std.process.Init) !void {
    _ = init.arena.allocator();
    const io = init.io;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    stdout_writer.print("Advent of code 2026\n", .{});

    day1.run(io);

    try stdout_writer.flush(); // Don't forget to flush!
}
