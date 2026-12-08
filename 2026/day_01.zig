const std = @import("std");
const buildin = @import("builtin");

const HashMap = std.AutoHashMap(u32, u32);

const delimiter: []const u8 = if (buildin.os.tag == .windows) "\r\n" else "\n";

fn getCounts(counts: *HashMap, input: []const u8) !void {
    var token_iter = std.mem.tokenizeAny(u8, input, delimiter);
    while (token_iter.next()) |token| {
        const key = std.fmt.parseInt(u32, token, 10) catch continue;
        if (counts.getPtr(key)) |value| {
            value.* += 1;
        } else {
            try counts.put(key, 1);
        }
    }
}

pub fn part1(input: []const u8) !u32 {
    var sa: std.heap.SafeAllocator = .init(std.heap.page_allocator, .{});
    defer _ = sa.deinit();
    const alloc = sa.allocator();

    var counts = HashMap.init(alloc);
    defer counts.deinit();
    try getCounts(&counts, input);

    var iter = counts.iterator();
    const result = findMostCommon(&iter);
    return result[0] * result[1] * result[2];
}

fn getIndexOfSmallest(counts: [3]u32) usize {
    if (counts[0] <= counts[1] and counts[0] <= counts[2]) return 0;
    if (counts[1] <= counts[0] and counts[1] <= counts[2]) return 1;
    return 2;
}

fn findMostCommon(iter: *HashMap.Iterator) [3]u32 {
    var values = [3]u32{ 0, 0, 0 };
    var counts = [3]u32{ 0, 0, 0 };
    var index: usize = 0;
    while (iter.next()) |entry| {
        const val = entry.value_ptr.*;
        const key = entry.key_ptr.*;
        if (val > counts[index]) {
            values[index] = key;
            counts[index] = val;
            index = getIndexOfSmallest(counts);
        }
    }
    return values;
}

pub fn part2(input: []u8) !u32 {
    var sa: std.heap.SafeAllocator = .init(std.heap.page_allocator, .{});
    defer _ = sa.deinit();
    const alloc = sa.allocator();

    var counts = HashMap.init(alloc);
    defer counts.deinit();
    try getCounts(&counts, input);

    var iter = counts.iterator();
    const result = findLeastCommon(&iter);
    return result[0] * result[1] * result[2];
}

fn getIndexOfBiggest(counts: [3]u32) usize {
    if (counts[0] >= counts[1] and counts[0] >= counts[2]) return 0;
    if (counts[1] >= counts[0] and counts[1] >= counts[2]) return 1;
    return 2;
}

fn findLeastCommon(iter: *HashMap.Iterator) [3]u32 {
    var values = [3]u32{ 0, 0, 0 };
    var counts = [3]u32{ std.math.maxInt(u32), std.math.maxInt(u32), std.math.maxInt(u32) };
    var index: usize = 0;
    while (iter.next()) |entry| {
        const val = entry.value_ptr.*;
        const key = entry.key_ptr.*;
        if (val < counts[index]) {
            values[index] = key;
            counts[index] = val;
            index = getIndexOfBiggest(counts);
        }
    }
    return values;
}
