const std = @import("std");
const builtin = @import("builtin");

const HashMap = std.AutoHashMap(u8, u32);

const COLORS = "roygbv";

const ColorIter = struct {
    index: usize = 0,
    len: usize,

    const init: ColorIter = .{
        .len = COLORS.len,
    };

    pub fn next(self: *ColorIter) ?u8 {
        if (self.index + 1 == self.len) {
            self.index = 0;
        } else {
            self.index += 1;
        }
        return COLORS[self.index];
    }
};

pub fn part1(input: []const u8) !u32 {
    var color_iter: ColorIter = .init;
    var dist: u32 = 0;
    for (input) |program_color| {
        if (!std.mem.containsAtLeastScalar(u8, COLORS, program_color, 1)) break;
        inner: while (color_iter.next()) |color| : (dist += 1) {
            if (color == program_color) {
                dist += 1;
                break :inner;
            }
        }
    }

    return dist;
}

fn getCounts(counts: *HashMap, input: []const u8) !void {
    for (input) |key| {
        if (counts.getPtr(key)) |value| {
            value.* += 1;
        } else {
            try counts.put(key, 1);
        }
    }
}

pub fn part2(input: []const u8) !u32 {
    var sa: std.heap.SafeAllocator = .init(std.heap.page_allocator, .{});
    defer _ = sa.deinit();
    const alloc = sa.allocator();

    var counts: HashMap = .init(alloc);
    defer counts.deinit();
    try getCounts(&counts, input);

    var dist: u32 = (counts.get('r') orelse 0) * 6;
    var next_dist: u32 = 5;
    for ("vbgyo") |color| {
        const count = counts.get(color) orelse 0;
        if (count == 0) {
            next_dist -= 1;
        } else if (count == 1) {
            dist += next_dist;
            next_dist = 5;
        } else {
            const count_dist = (count - 1) * 6;
            dist += next_dist + count_dist;
            next_dist = 5;
        }
    }

    return dist;
}

test "Part 1 - case 1" {
    const input = "obbvb";
    const answ = try part1(input);
    try std.testing.expectEqual(16, answ);
}

test "Part 1 - case 2" {
    const input = "roygbv";
    const answ = try part1(input);
    try std.testing.expectEqual(11, answ);
}

test "Part 1 - case 3" {
    const input = "vbgyor";
    const answ = try part1(input);
    try std.testing.expectEqual(30, answ);
}

test "Part 1 - case 4" {
    const input = "vvvvvv";
    const answ = try part1(input);
    try std.testing.expectEqual(35, answ);
}

test "Part 2 - case 1" {
    const input = "rybryb";
    const answ = try part2(input);
    try std.testing.expectEqual(32, answ);
}

test "Part 2 - case 2" {
    const input = "vrvbvg";
    const answ = try part2(input);
    try std.testing.expectEqual(33, answ);
}

test "Part 2 - case 3" {
    const input = "groovyyoyo";
    const answ = try part2(input);
    try std.testing.expectEqual(55, answ);
}

test "Part 2 - case 4" {
    const input = "roygbvroygbvroygbv";
    const answ = try part2(input);
    try std.testing.expectEqual(103, answ);
}
