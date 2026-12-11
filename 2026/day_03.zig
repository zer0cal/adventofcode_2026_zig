const std = @import("std");
const builtin = @import("builtin");

pub fn println(comptime fmt: []const u8, args: anytype) void {
    std.debug.print(fmt ++ "\n", args);
}

const delimiter = if (builtin.os.tag == .windows) "\r\n" else "\n";

const TREE = '#';

pub fn part1(input: []const u8) !u32 {
    var token_iter = std.mem.tokenizeAny(u8, input, delimiter);
    var squares_count: u32 = 0;
    var i: usize = 0;
    while (token_iter.next()) |line| : (i += 1) {
        for (0..line.len - 1) |j| {
            if (line[j] == TREE) squares_count += countSquares(input, @intCast(i), @intCast(j), @intCast(line.len));
        }
    }

    return squares_count;
}

fn getIndex(i: isize, j: isize, len: isize) usize {
    return @intCast((len + delimiter.len) * i + j);
}

fn countSquares(input: []const u8, i: isize, j: isize, len: isize) u32 {
    var count: u32 = 0;
    var n: isize = 1;
    while (i + n < len and j + n < len) : (n += 1) {
        const tr_index = getIndex(i, j + n, len);
        if (input[tr_index] != TREE) continue;

        const bl_index = getIndex(i + n, j, len);
        if (input[bl_index] != TREE) continue;

        const br_index = getIndex(i + n, j + n, len);
        if (input[br_index] != TREE) continue;

        count += 1;
    }
    return count;
}

pub fn part2(input: []const u8) !u32 {
    var token_iter = std.mem.tokenizeAny(u8, input, delimiter);
    var squares_count: u32 = 0;
    var i: usize = 0;
    while (token_iter.next()) |line| : (i += 1) {
        for (0..line.len - 1) |j| {
            if (line[j] == TREE) {
                squares_count += countRotatedSquares(input, @intCast(i), @intCast(j), @intCast(line.len));
            }
        }
    }

    return squares_count;
}

fn countRotatedSquares(input: []const u8, i: isize, j: isize, len: isize) u32 {
    var count: u32 = 0;
    var n: isize = 1;
    while (i + n < len and j + n < len) : (n += 1) {
        var m: isize = 0;
        inner: while (j + n < len and i + n + m < len and j - m >= 0) : (m += 1) {
            const tr_index = getIndex(i + m, j + n, len);
            if (input[tr_index] != TREE) continue :inner;

            const bl_index = getIndex(i + n, j - m, len);
            if (input[bl_index] != TREE) continue :inner;

            const br_index = getIndex(i + n + m, j + n - m, len);
            if (input[br_index] != TREE) continue :inner;

            count += 1;
        }
    }
    return count;
}
