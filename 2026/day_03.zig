const std = @import("std");
const builtin = @import("builtin");
const print = std.debug.print;

const delimiter: []const u8 = if (builtin.os.tag == .windows) "\r\n" else "\n";

const TREE = '#';

pub fn part1(input: []const u8) !u32 {
    var token_iter = std.mem.tokenizeAny(u8, input, delimiter);
    var squares_count: u32 = 0;
    var i: usize = 0;
    while (token_iter.next()) |line| : (i += 1) {
        for (0..line.len - 1) |j| {
            if (line[j] == TREE) squares_count += countSquares(input, i, j, line.len);
        }
    }

    return squares_count;
}

fn getTopLeftIndex(i: usize, j: usize, len: usize) usize {
    return (len + delimiter.len) * i + j;
}

fn getTopRightIndex(i: usize, j: usize, len: usize, n: usize) usize {
    return (len + delimiter.len) * i + j + n;
}

fn getBottomLeftIndex(i: usize, j: usize, len: usize, n: usize) usize {
    return (len + delimiter.len) * (i + n) + j;
}

fn getBottomRightIndex(i: usize, j: usize, len: usize, n: usize) usize {
    return (len + delimiter.len) * (i + n) + j + n;
}

fn countSquares(input: []const u8, i: usize, j: usize, len: usize) u32 {
    var count: u32 = 0;
    var n: usize = 1;
    while (i + n < len and j + n < len) : (n += 1) {
        const tr_index = getTopRightIndex(i, j, len, n);
        if (input[tr_index] != TREE) continue;

        const bl_index = getBottomLeftIndex(i, j, len, n);
        if (input[bl_index] != TREE) continue;

        const br_index = getBottomRightIndex(i, j, len, n);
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
            if (line[j] == TREE) squares_count += countSquares(input, i, j, line.len);
        }
    }

    return squares_count;
}

fn countRotatedSquares(input: []const u8, i: usize, j: usize, len: usize) u32 {
    _ = input;
    _ = i;
    _ = j;
    _ = len;
    @panic("TODO");
}

const expectEq = std.testing.expectEqual;

test "Part 1 - case 1" {
    const input = "#...#\r\n.....\r\n.....\r\n.....\r\n#...#";

    try expectEq(1, part1(input));
}

test "Part 1 - case 2" {
    const input = ".#..#\r\n.....\r\n.....\r\n.#..#\r\n.....";
    try expectEq(1, part1(input));
}
