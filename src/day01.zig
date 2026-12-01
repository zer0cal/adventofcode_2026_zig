const std = @import("std");
const Io = std.Io;

pub fn run(io: Io) void {
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    stdout_writer.print("Day 1: Dusty Shed\n", .{});

    try stdout_writer.flush(); // Don't forget to flush!
}
