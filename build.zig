/// A convenience build script for Advent of Code solutions.
///
/// The directory containing this file is expected as the following layout.
/// Leading zeroes in names are necessary.
///
/// ```
/// build.zig
/// input/
///     2015/
///         day01.txt
///         day02.txt
///         ...
///         i-will-be-ignored.*
/// 2015/
///     day_01.zig
///     day_02.zig
///     ...
///     i_will_be_ignored_unless_imported.zig
/// ```
const This = @This();

/// Increment if out-of-date
pub const current_year = "2026";

pub fn build(b: *Build) (error{OutOfMemory})!void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(
        OptimizeMode,
        "optimize",
        "Optimization mode for solution executables (default: Debug)",
    ) orelse OptimizeMode.Debug;

    const run_step = b.step("solve", "Run and print solution(s)");
    const test_step = b.step("test", "Run unit tests for solution(s)");

    const day_flag_name = "day";
    const days_option = b.option(
        []const u8,
        day_flag_name,
        "Solution day(s), e.g. '5', '1...7', '...12' (end-inclusive)",
    );
    const year = b.option(
        []const u8,
        "year",
        b.fmt("Solution directory (default: {s})", .{ current_year }),
    ) orelse current_year;
    const timer = b.option(
        bool,
        "time",
        "Print performance time of each solution (default: false)",
    ) orelse false;
    const bench = b.option(
        bool,
        "bench",
        "Benchmark each solution (default: false)",
    ) orelse false;
    const bench_iter = b.option(
        u32,
        "bench-iter",
        "How many iterations to run benchmarked solutions (default: 10000)",
    ) orelse 10000;
    const part = b.option(
        enum { @"1", @"2", both },
        "part",
        "Select which solution part to run (default: both)",
    ) orelse .both;

    const write_runner_source = b.addWriteFiles();
    const runner_path = write_runner_source.add("aoc_runner.zig", runner_source);
    const runner_mod = b.createModule(.{
        .root_source_file = runner_path,
        .target = target,
        .optimize = optimize,
    });
    const runner_exe = b.addExecutable(.{
        .name = b.fmt("advent-of-code-{s}", .{year}),
        .root_module = runner_mod,
    });
    runner_exe.step.dependOn(&write_runner_source.step);
    const run_cmd = b.addRunArtifact(runner_exe);
    run_step.dependOn(&run_cmd.step);
    run_cmd.setCwd(b.path("./"));

    b.installArtifact(runner_exe);

    const runner_day_options = b.addOptions();
    runner_day_options.addOption(bool, "timer", timer);
    runner_day_options.addOption(bool, "bench", bench);
    runner_day_options.addOption(u32, "bench_iter", bench_iter);
    runner_day_options.addOption([]const u8, "year", year);
    runner_day_options.addOption(@TypeOf(part), "part", part);
    defer runner_mod.addOptions("days", runner_day_options);

    if (days_option) |days_string| {
        if (parseIntRange(b.allocator, days_string, Day)) |days| {
            defer b.allocator.free(days);

            runner_day_options.addOption(usize, "start", days[0]);
            runner_day_options.addOption(usize, "count", days.len);

            for (days) |day| {
                if (day > 31) break;
                const day_path = b.path(b.fmt("{s}/day_{d:0>2}.zig", .{ year, day }));
                const day_mod = b.createModule(.{
                    .root_source_file = day_path,
                    .target = target,
                    .optimize = optimize,
                });
                runner_mod.addImport(b.fmt("day_{d}", .{day}), day_mod);
                const day_test = b.addTest(.{
                    .name = b.fmt("day-{d}-test", .{day}),
                    .root_module = day_mod,
                });
                const run_day_test = b.addRunArtifact(day_test);
                test_step.dependOn(&run_day_test.step);
            }
        } else |err| {
            const fail = b.addFail( switch (err) {
                error.OutOfMemory => |e| return e,
                error.Overflow => b.fmt("Out-of-range integer in string '{s}'", .{ days_string }),
                error.InvalidCharacter => b.fmt("Invalid range string '{s}'", .{ days_string }),
            });
            run_step.dependOn(&fail.step);
            test_step.dependOn(&fail.step);
        }
    } else {
        const fail = b.addFail("Please select the solution day(s) using -D" ++ day_flag_name);
        run_step.dependOn(&fail.step);
        test_step.dependOn(&fail.step);

        runner_day_options.addOption(usize, "start", 0);
        runner_day_options.addOption(usize, "count", 0);
    }
}

/// End-inclusive, optionally implicit start at 1, integer range syntax parsing.
/// Caller must free the returned slice (even if `len==1`).
fn parseIntRange(
    allocator: Allocator,
    string: []const u8,
    comptime T: type,
) (fmt.ParseIntError || Allocator.Error)![]const T {
    const dot_index: ?usize = for (string, 0..) |char, i| {
        if (char == '.') break i;
    } else null;
    if (dot_index) |first_dot_index| {
        const second_str_idx = first_dot_index + 3;
        if (second_str_idx >= string.len) return error.InvalidCharacter;
        if (!std.mem.eql(u8, "...", string[first_dot_index..][0..3])) return error.InvalidCharacter;
        const first_str = string[0..first_dot_index];
        const second_str = string[second_str_idx..];
        const start: T = if (first_str.len == 0) @as(T, 1) else try fmt.parseUnsigned(T, first_str, 10);
        const last: T = try fmt.parseUnsigned(T, second_str, 10);
        if (start > last) return error.InvalidCharacter;
        const list = try allocator.alloc(T, last-start+1);
        for (list, start..) |*entry, i| entry.* = @intCast(i);
        return list;
    } else {
        const int = try fmt.parseUnsigned(T, string, 10);
        const list = try allocator.alloc(T, 1);
        list[0] = int;
        return list;
    }
}

test parseIntRange {
    const allocator = testing.allocator;
    {
        const expected: []const u8 = &.{ 82 };
        const actual: []const u8 = try parseIntRange(allocator, "82", u8);
        try testing.expectEqualDeep(expected, actual);
        allocator.free(actual);
    }
    {
        const expected: []const u8 = &.{ 3, 4, 5 };
        const actual: []const u8 = try parseIntRange(allocator, "3...5", u8);
        try testing.expectEqualDeep(expected, actual);
        allocator.free(actual);
    }
    {
        const expected: []const u8 = &.{ 1, 2, 3, 4, 5, 6 };
        const actual: []const u8 = try parseIntRange(allocator, "...6", u8);
        try testing.expectEqualDeep(expected, actual);
        allocator.free(actual);
    }
    {
        const expected: []const u8 = &.{ 4 };
        const actual: []const u8 = try parseIntRange(allocator, "4...4", u8);
        try testing.expectEqualDeep(expected, actual);
        allocator.free(actual);
    }
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "5...4", u8));
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "5...", u8));
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "3.4", u8));
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "foo", u8));
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "f...oo", u8));
    try testing.expectError(error.InvalidCharacter, parseIntRange(allocator, "5....4", u8));
    try testing.expectError(error.Overflow, parseIntRange(allocator, "256", u8));
}

pub const Day = u8;

// This allows the entire helper script to live in a single distributable file.
pub const runner_source: [:0]const u8 = @embedFile("runner.zig");

const Allocator = std.mem.Allocator;
const OptimizeMode = std.builtin.OptimizeMode;

const testing = std.testing;
const fmt = std.fmt;

const Build = std.Build;
const std = @import("std");
