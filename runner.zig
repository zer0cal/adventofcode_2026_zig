const std = @import("std");
const days = @import("days");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const comptimePrint = std.fmt.comptimePrint;
const bufPrint = std.fmt.bufPrint;

var solution_write_buffer: [2048]u8 = undefined;
var day_tasks: [days.count][2]DayTask = @splat(.{ .init, .init });
const day_modules: [days.count]type = modules: {
    var modules: [days.count]type = undefined;
    for (&modules, days.start..) |*module, i| module.* = DayModule(i);
    break :modules modules;
};
var benchmarks: [days.bench_iter]u64 = undefined;
var real_timer_res: ?Io.Duration = null;
var perf_timer_res: ?Io.Duration = null;
const time_solutions = days.timer or days.bench;

pub fn main(init: std.process.Init) !void {
    if (Io.Clock.real.resolution(init.io)) |res| {
        if (res.nanoseconds != 0) real_timer_res = res;
    } else |err| switch (err) {
        error.ClockUnavailable => {},
        error.Unexpected => |e| return e,
    }
    if (Io.Clock.cpu_thread.resolution(init.io)) |res| {
        if (res.nanoseconds != 0) perf_timer_res = res;
    } else |err| switch (err) {
        error.ClockUnavailable => {},
        error.Unexpected => |e| return e,
    }
    const real_timer_supported = real_timer_res != null;
    const perf_timer_supported = perf_timer_res != null;
    if (time_solutions and !real_timer_supported) std.log.warn("system wall-clock time unavailable", .{});
    if (time_solutions and !perf_timer_supported) {
        if (real_timer_supported) {
            std.log.warn("system performance time unavailable, falling back to wall-clock time", .{});
        } else {
            std.log.warn("system performance time unavailable", .{});
        }
    }
    {
        const cwd: Io.Dir = .cwd();
        const input_dir_path = "input/" ++ days.year;
        const input_dir: Io.Dir = cwd.openDir(init.io, input_dir_path, .{}) catch |err| return err: {
            std.log.err("failed to access {s}/: {t}", .{ input_dir_path, err });
            if (cwd.realPathFileAlloc(init.io, input_dir_path, init.gpa)) |real_path| {
                defer init.gpa.free(real_path);
                // Print the absolute path if possible to be less confusing about expected directory structure
                std.log.info("expected problem input directory at {s}/", .{real_path});
            } else |_| {
                std.log.info("expected problem input directory at ./{s}/", .{input_dir_path});
            }
            break :err {};
        };
        defer input_dir.close(init.io);

        {
            const progress = std.Progress.start(init.io, .{
                .estimated_total_items = days.count * 2,
                .root_name = if (days.bench) "benchmark solutions" else "run solutions",
            });
            defer progress.end();

            if (time_solutions and (perf_timer_supported or real_timer_supported)) {
                const task_config: DayTask.Config = .{
                    .timer = if (days.bench) .benchmark else .timed,
                };
                inline for (&day_tasks, day_modules, days.start..) |*day_task, day_module, day_number| {
                    runDayPartFn(day_number, day_module)(init.io, init.gpa, day_task, input_dir, task_config, progress);
                }
            } else {
                const task_config: DayTask.Config = .{
                    .timer = .untimed,
                };
                var group: Io.Group = .init;
                inline for (&day_tasks, day_modules, days.start..) |*day_task, day_module, day_number| {
                    group.async(
                        init.io,
                        runDayPartFn(day_number, day_module),
                        .{ init.io, init.gpa, day_task, input_dir, task_config, progress },
                    );
                }
                try group.await(init.io);
            }
        }
    }

    const locked_stderr = try init.io.lockStderr(&solution_write_buffer, null);
    defer init.io.unlockStderr();
    const term = locked_stderr.terminal();

    var error_count: u8 = 0;
    var total_ns: i96 = 0;
    var saw_invalid_signature: bool = false;
    var total_bench_iters: u64 = 0;
    for (day_tasks, days.start..) |day_task_pair, day_number| {
        for (day_task_pair, 1..3) |day_task, part_number| {
            error_count += @intFromBool(day_task.answer_is_err);
            if (day_task.total_time) |dur| total_ns += dur.toNanoseconds();
            switch (day_task.status) {
                .unvisited => std.log.err(
                    "unvisited task: day {d} part {d} (bug in solution runner)",
                    .{ day_number, part_number },
                ),
                .missing_solution => {},
                else => |status| {
                    try term.setColor(.cyan);
                    try term.writer.print("[{d:0>2}/{d}]", .{ day_number, part_number });
                    try term.setColor(.reset);
                    try term.writer.writeByte(' ');
                    switch (status) {
                        .unvisited, .missing_solution => unreachable,
                        .invalid_solution_signature => {
                            try term.setColor(.red);
                            try term.writer.print("unsupported day_{d:0>2}.part{d} function type", .{ day_number, part_number });
                            try term.setColor(.reset);
                            saw_invalid_signature = true;
                        },
                        .missing_file => |err| {
                            try term.setColor(.red);
                            try term.writer.print("failed to open input file day{d:0>2}.txt: {t}", .{ day_number, err });
                            try term.setColor(.reset);
                        },
                        .answered_untimed => {
                            try day_task.termPrintAnswer(term);
                        },
                        .answered_timed => |timed| {
                            try term.setColor(.bright_black);
                            try term.writer.print("({f})", .{timed});
                            try term.setColor(.reset);
                            try term.writer.writeByte(' ');
                            try day_task.termPrintAnswer(term);
                        },
                        .answered_benchmarked => |benchmarked| {
                            total_bench_iters += days.bench_iter;

                            try day_task.termPrintAnswer(term);
                            const differed = benchmarked.answer_differed_count;
                            if (differed != 0) {
                                try term.setColor(.red);
                                try term.writer.print(" final ^ (answer changed {d} times)", .{differed});
                                try term.setColor(.reset);
                                try term.writer.writeByte('\n');
                            }

                            try term.writer.splatByteAll(' ', 2);
                            try term.setColor(.bright_black);
                            try term.writer.writeAll("\xce\xbc\xc2\xb1\xcf\x83: ");
                            try term.setColor(.reset);
                            try term.writer.print("{f} \xc2\xb1 {f}\n  ", .{
                                Io.Duration.fromNanoseconds(benchmarked.marks.mean_ns),
                                Io.Duration.fromNanoseconds(@intFromFloat(benchmarked.marks.stddev)),
                            });

                            try term.setColor(.bright_black);
                            try term.writer.writeAll("med:");
                            try term.setColor(.reset);
                            try term.writer.print(" {f}\n  ", .{
                                Io.Duration.fromNanoseconds(benchmarked.marks.median_ns),
                            });

                            try term.setColor(.bright_black);
                            try term.writer.writeAll("min:");
                            try term.setColor(.reset);
                            try term.writer.print(" {f}\n  ", .{
                                Io.Duration.fromNanoseconds(benchmarked.marks.min_ns),
                            });

                            try term.setColor(.bright_black);
                            try term.writer.writeAll("max:");
                            try term.setColor(.reset);
                            try term.writer.print(" {f}", .{
                                Io.Duration.fromNanoseconds(benchmarked.marks.max_ns),
                            });
                        },
                    }
                    try term.writer.writeByte('\n');
                },
            }
        }
    }
    if (total_ns != 0) {
        try term.writer.print("Total elapsed {t} clock time in solution code: {f}\n", .{
            // For solution timing, we always prefer the cpu timer first
            if (perf_timer_supported) Io.Clock.cpu_thread else Io.Clock.real,
            Io.Duration.fromNanoseconds(total_ns),
        });
        if (total_bench_iters != 0) {
            try term.writer.print("(over all {d} benchmark iterations)\n", .{total_bench_iters});
        }
    }
    if (saw_invalid_signature) {
        std.log.info("solution function may be: fn ([]const u8) anytype", .{});
        std.log.info("solution function may be: fn ([]u8) anytype", .{});
    }
}

pub fn runDayPartFn(
    comptime day_number: usize,
    comptime day_module: type,
) fn (Io, Allocator, *[2]DayTask, Io.Dir, DayTask.Config, std.Progress.Node) void {
    const has_solution_fn_1 =
        (days.part == .both or days.part == .@"1") and
        @hasDecl(day_module, "part1") and isSolutionFn(@TypeOf(day_module.part1));
    const has_solution_fn_2 =
        (days.part == .both or days.part == .@"2") and
        @hasDecl(day_module, "part2") and isSolutionFn(@TypeOf(day_module.part2));
    return struct {
        fn inner(
            io: Io,
            gpa: Allocator,
            task: *[2]DayTask,
            input_dir: Io.Dir,
            config: DayTask.Config,
            progress: std.Progress.Node,
        ) void {
            if (!has_solution_fn_1 and !has_solution_fn_2) {
                task[0].status = .missing_solution;
                task[1].status = .missing_solution;
                progress.completeOne();
                progress.completeOne();
                return;
            }
            const input_1, const input_2 = inputs: {
                const input_file = input_dir.openFile(
                    io,
                    comptimePrint("day{d:0>2}.txt", .{day_number}),
                    .{
                        .mode = .read_only,
                        .allow_directory = false,
                        .lock = .shared,
                    },
                ) catch |err| return missingFileExit(task, progress, err);
                defer input_file.close(io);
                var input_file_reader = input_file.reader(io, &.{});
                const input_1 = input_file_reader.interface.allocRemaining(gpa, .unlimited) catch |err| switch (err) {
                    error.ReadFailed => return missingFileExit(task, progress, input_file_reader.err orelse error.ReadFailed),
                    else => |e| return missingFileExit(task, progress, e),
                };
                // Because we allow the user to mutate the input,
                // duplicate it to prevent errors caused by
                // attempting to use mutated part 1 input in part 2
                const input_2 = gpa.dupe(u8, input_1) catch |err| return err: {
                    gpa.free(input_1);
                    break :err missingFileExit(task, progress, err);
                };
                break :inputs .{ input_1, input_2 };
            };
            defer {
                gpa.free(input_2);
                gpa.free(input_1);
            }
            inline for (
                task,
                .{ has_solution_fn_1, has_solution_fn_2 },
                .{ "part1", "part2" },
                .{ .@"1", .@"2" },
                .{ input_1, input_2 },
                .{ input_2, input_1 },
                .{
                    comptimePrint("day {d} part 1", .{day_number}),
                    comptimePrint("day {d} part 2", .{day_number}),
                },
            ) |*task_part, has_solution_fn, part_n, part_enum, input, other_input, name| {
                if (comptime has_solution_fn) {
                    const solution_fn = @field(day_module, part_n);
                    task_part.run(io, progress, input, other_input, solution_fn, name, config);
                } else {
                    task_part.status =
                        if (@hasDecl(day_module, part_n) and (days.part == .both or days.part == part_enum))
                            .invalid_solution_signature
                        else
                            .missing_solution;
                    progress.completeOne();
                }
            }
        }

        inline fn missingFileExit(task: *[2]DayTask, progress: std.Progress.Node, err: DayTask.Status.MissingFileError) void {
            task[0].status = .{ .missing_file = err };
            task[1].status = .{ .missing_file = err };
            progress.completeOne();
            progress.completeOne();
        }
    }.inner;
}

const DayTask = struct {
    status: Status,
    answer_buf: [64]u8,
    answer_len: u8,
    answer_is_err: bool,
    total_time: ?Io.Duration,

    pub const init: DayTask = .{
        .status = .unvisited,
        .answer_buf = undefined,
        .answer_len = 0,
        .answer_is_err = false,
        .total_time = null,
    };

    pub fn run(
        task: *DayTask,
        io: Io,
        progress: std.Progress.Node,
        input: []u8,
        other_input: []u8,
        solutionFn: anytype,
        name: []const u8,
        config: Config,
    ) void {
        const task_progress = progress.start(name, 0);
        defer task_progress.end();
        switch (config.timer) {
            .untimed => {
                const solution = solutionFn(input);
                task.addAnswer(solution);
                task.status = .answered_untimed;
            },
            .timed => {
                var worker = startUpdateWorker(io, task_progress, name);
                defer stopUpdateWorker(io, &worker);
                const start_time = startPerfTime(io);
                const solution = solutionFn(input);
                const elapsed = elapsedPerfTime(io, start_time);
                task.addAnswer(solution);
                task.status = .{ .answered_timed = elapsed };
                task.total_time = elapsed;
            },
            .benchmark => {
                task_progress.setEstimatedTotalItems(benchmarks.len);
                var worker = startUpdateWorker(io, task_progress, name);
                defer stopUpdateWorker(io, &worker);
                var answer_variants: u32 = 0;
                var first_answer: bool = true;
                var last_answer: @typeInfo(@TypeOf(solutionFn)).@"fn".return_type.? = undefined;
                var total_time: i96 = 0;
                for (&benchmarks) |*benchmark| {
                    // If the user mutates input in one iteration, it must be reset for the next
                    @memcpy(input, other_input);
                    const start_time = startPerfTime(io);
                    const solution = solutionFn(input);
                    const elapsed = elapsedPerfTime(io, start_time);
                    if (!first_answer and !std.meta.eql(solution, last_answer)) answer_variants +|= 1;
                    last_answer = solution;
                    first_answer = false;
                    benchmark.* = narrowDuration(elapsed);
                    total_time += elapsed.nanoseconds;
                    task_progress.completeOne();
                }
                task.addAnswer(last_answer);
                const marks: Benchmark = compute: {
                    const sub_task = task_progress.start("compute benchmarks", 0);
                    defer sub_task.end();
                    const stats: Benchmark = .compute(&benchmarks);
                    break :compute stats;
                };
                task.status = .{ .answered_benchmarked = .{
                    .marks = marks,
                    .answer_differed_count = answer_variants,
                } };
                task.total_time = .{ .nanoseconds = total_time };
            },
        }
    }

    pub fn addAnswer(task: *DayTask, answer: anytype) void {
        if (@typeInfo(@TypeOf(answer)) == .error_union) {
            if (answer) |a| {
                task.addAnswerInner(a);
            } else |err| {
                task.addAnswerError(err);
            }
        } else {
            task.addAnswerInner(answer);
        }
    }

    fn addAnswerInner(task: *DayTask, answer: anytype) void {
        task.answer_len = bufPrintAnswer(
            &task.answer_buf,
            answer,
        ) catch task.answer_buf.len + 1;
    }

    pub fn addAnswerError(task: *DayTask, err: anyerror) void {
        const name = @errorName(err);
        const len = @min(name.len, task.answer_buf.len);
        @memcpy(task.answer_buf[0..len], name[0..len]);
        task.answer_len = @intCast(name.len);
        task.answer_is_err = true;
    }

    pub fn termPrintAnswer(task: *const DayTask, terminal: Io.Terminal) Io.Terminal.SetColorError!void {
        if (task.answer_is_err) {
            try terminal.setColor(.red);
            try terminal.writer.writeAll("error.");
            try terminal.writer.writeAll(task.getAnswer());
            try terminal.setColor(.reset);
        } else {
            try terminal.writer.writeAll(task.getAnswer());
        }
    }

    pub fn getAnswer(task: *const DayTask) []const u8 {
        if (task.answer_len > task.answer_buf.len) {
            return &task.answer_buf;
        } else {
            return task.answer_buf[0..task.answer_len];
        }
    }

    pub fn answerOverflowed(task: DayTask) bool {
        return task.answer_len > task.answer_buf.len;
    }

    pub fn writeAnswer(task: *const DayTask, writer: *Io.Writer) Io.Writer.Error!void {
        if (task.answer_len > task.answer_buf.len) {
            try writer.writeAll(&task.answer_buf);
            try writer.writeAll(" ... (overflow)");
        } else {
            try writer.writeAll(task.answer_buf[0..task.answer_len]);
        }
    }

    pub const Status = union(enum) {
        unvisited,
        missing_solution,
        invalid_solution_signature,
        missing_file: MissingFileError,
        answered_untimed,
        answered_timed: Io.Duration,
        answered_benchmarked: BenchmarkAnswer,

        pub const MissingFileError = Io.File.OpenError || Io.File.Reader.Error || Io.Reader.LimitedAllocError;
    };

    pub const BenchmarkAnswer = struct {
        marks: Benchmark,
        answer_differed_count: u32,
    };

    pub const Config = struct {
        timer: Timer,

        pub const Timer = enum {
            untimed,
            timed,
            benchmark,
        };
    };
};

fn startPerfTime(io: Io) Io.Timestamp {
    if (perf_timer_res != null) {
        return .now(io, .cpu_thread);
    } else if (real_timer_res != null) {
        return .now(io, .real);
    } else {
        // Assert that we never enter a code path that will try to use timers
        // if no timers are available
        unreachable;
    }
}

fn elapsedPerfTime(io: Io, start: Io.Timestamp) Io.Duration {
    if (perf_timer_res != null) {
        return start.untilNow(io, .cpu_thread);
    } else if (real_timer_res != null) {
        return start.untilNow(io, .real);
    } else {
        // Assert that we never enter a code path that will try to use timers
        // if no timers are available
        unreachable;
    }
}

fn narrowDuration(duration: Io.Duration) u32 {
    const nanoseconds = duration.toNanoseconds();
    if (nanoseconds > std.math.maxInt(u32)) {
        std.log.err("benchmark duration nanoseconds {d} overflows u32: truncating", .{nanoseconds});
        return std.math.maxInt(u32);
    } else if (nanoseconds < std.math.minInt(u32)) {
        // Yes it's zero
        std.log.err("benchmark duration nanoseconds {d} underflows u32: truncating", .{nanoseconds});
        return std.math.minInt(u32);
    } else {
        return @intCast(nanoseconds);
    }
}

fn updateTaskTimer(
    io: Io,
    task_progress: std.Progress.Node,
    name: []const u8,
    start_time: Io.Timestamp,
) Io.Cancelable!void {
    var buf: [80]u8 = undefined;
    while (true) {
        const seconds_passed = start_time.untilNow(io, .real).toSeconds();
        const minutes = @divFloor(seconds_passed, 60);
        const seconds_in = @abs(seconds_passed - (minutes * 60));
        const fmt_name = bufPrint(&buf, "{s} ({d}:{d:0>2})", .{ name, minutes, seconds_in }) catch &buf;
        task_progress.setName(fmt_name);
        try io.sleep(.fromSeconds(1), .real);
    }
}

fn startUpdateWorker(io: Io, progress: std.Progress.Node, name: []const u8) ?Io.Future(Io.Cancelable!void) {
    if (real_timer_res == null) return null;
    const worker = io.concurrent(updateTaskTimer, .{ io, progress, name, .now(io, .real) }) catch return null;
    return worker;
}

fn stopUpdateWorker(io: Io, worker: *?Io.Future(Io.Cancelable!void)) void {
    if (worker.*) |*future| _ = future.cancel(io) catch {};
}

const Benchmark = struct {
    min_ns: u64,
    max_ns: u64,
    sum_ns: u64,
    mean_ns: u64,
    median_ns: u64,
    stddev: f64,

    pub fn compute(times_ns: []u64) Benchmark {
        std.mem.sort(u64, times_ns, {}, std.sort.asc(u64));
        const min_ns: u64 = times_ns[0];
        const max_ns: u64 = times_ns[times_ns.len - 1];
        const sum_ns: u64 = sum: {
            var sum: u64 = 0;
            for (times_ns) |ns| sum += ns;
            break :sum sum;
        };
        const mean_ns: u64 = sum_ns / times_ns.len;
        const mid = @divTrunc(times_ns.len, 2);
        const median_ns: u64 =
            if (times_ns.len % 2 == 1) times_ns[mid] else @divTrunc(times_ns[mid - 1] + times_ns[mid], 2);
        const stddev: f64 = stddev: {
            var total: f64 = 0.0;
            const mean_ns_f: f64 = @floatFromInt(mean_ns);
            for (times_ns) |ns| {
                const ns_f: f64 = @floatFromInt(ns);
                const diff = ns_f - mean_ns_f;
                total += diff * diff;
            }
            const variance = total / @as(f64, @floatFromInt(times_ns.len));
            break :stddev @sqrt(variance);
        };
        return .{
            .min_ns = min_ns,
            .max_ns = max_ns,
            .sum_ns = sum_ns,
            .mean_ns = mean_ns,
            .median_ns = median_ns,
            .stddev = stddev,
        };
    }
};

fn isSolutionFn(Fn: type) bool {
    switch (@typeInfo(Fn)) {
        .@"fn" => |f| return f.param_attrs.len == 1 and
            (f.param_types[0] == []u8 or f.param_types[0] == []const u8) and
            f.return_type != null and
            isPrintableReturnType(f.return_type.?),
        else => return false,
    }
}

fn bufPrintAnswer(buf: []u8, answer: anytype) std.fmt.BufPrintError!u8 {
    const T = @TypeOf(answer);
    if (T == []const u8 or T == []u8 or T == [:0]const u8 or T == [:0]u8) {
        return bufPrintLen(buf, "{s}", .{});
    }
    switch (@typeInfo(T)) {
        .void => return bufPrintLen(buf, "{{}}", .{}),
        .bool => return if (answer)
            bufPrintLen(buf, "true", .{})
        else
            bufPrintLen(buf, "false", .{}),
        .int, .float => return bufPrintLen(buf, "{d}", .{answer}),
        .@"enum" => return if (std.enums.tagName(T, answer)) |tag_name|
            bufPrintLen(buf, "{s}", .{tag_name})
        else
            bufPrintLen(buf, "{d}", .{@backingInt(answer)}),
        .@"struct", .@"union" => return bufPrintLen(buf, "{f}", .{answer}),
        .optional => return if (answer) |inner|
            bufPrintAnswer(buf, inner)
        else
            bufPrintLen(buf, "null", .{}),
        else => {},
    }
    return bufPrintAnswer(buf, "{any}", .{answer});
}

inline fn bufPrintLen(buf: []u8, comptime fmt: []const u8, args: anytype) std.fmt.BufPrintError!u8 {
    return @intCast((try bufPrint(buf, fmt, args)).len);
}

fn isPrintableReturnType(T: type) bool {
    return switch (@typeInfo(T)) {
        .void, .bool, .int, .float, .@"enum" => true,
        .pointer => |pointer| switch (pointer.size) {
            .slice => isPrintableReturnType(pointer.child),
            .many => pointer.sentinel_ptr != null and isPrintableReturnType(pointer.child),
            else => false,
        },
        .array => |array| isPrintableReturnType(array.child),
        .@"struct", .@"union" => if (@hasDecl(T, "format"))
            @TypeOf(T.format) == fn (T, *Io.Writer) Io.Writer.Error!void
        else
            false,
        .optional => |optional| isPrintableReturnType(optional.child),
        .error_union => |error_union| @typeInfo(error_union.payload) != .error_union and
            isPrintableReturnType(error_union.payload),
        else => false,
    };
}

/// `@import` requires a string literal
fn DayModule(comptime day: usize) type {
    return switch (day) {
        1 => @import("day_1"),
        2 => @import("day_2"),
        3 => @import("day_3"),
        4 => @import("day_4"),
        5 => @import("day_5"),
        6 => @import("day_6"),
        7 => @import("day_7"),
        8 => @import("day_8"),
        9 => @import("day_9"),
        10 => @import("day_10"),
        11 => @import("day_11"),
        12 => @import("day_12"),
        13 => @import("day_13"),
        14 => @import("day_14"),
        15 => @import("day_15"),
        16 => @import("day_16"),
        17 => @import("day_17"),
        18 => @import("day_18"),
        19 => @import("day_19"),
        20 => @import("day_20"),
        21 => @import("day_21"),
        22 => @import("day_22"),
        23 => @import("day_23"),
        24 => @import("day_24"),
        25 => @import("day_25"),
        26 => @import("day_26"),
        27 => @import("day_27"),
        28 => @import("day_28"),
        29 => @import("day_29"),
        30 => @import("day_30"),
        31 => @import("day_31"),
        // This could go on, but there are only 31 possible days in December
        else => @compileError(comptimePrint("unsupported day number {d}", .{day})),
    };
}
