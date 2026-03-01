const std = @import("std");

const Entry = struct {
    key: []const u8,
    value: u32,
};

const HashMap = struct {
    buckets: std.ArrayList(std.ArrayList(Entry)),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, initial_buckets: usize) !HashMap {
        var buckets = try std.ArrayList(std.ArrayList(Entry)).initCapacity(allocator, initial_buckets);

        var i: usize = 0;
        while (i < initial_buckets) : (i += 1) {
            buckets.addOneAssumeCapacity().* = try std.ArrayList(Entry).initCapacity(allocator, 1);
        }

        return .{
            .buckets = buckets,
            .allocator = allocator,
        };
    }

    pub fn deinit(self: *HashMap) void {
        for (self.buckets.items) |*bucket| {
            bucket.deinit(self.allocator);
        }
        self.buckets.deinit(self.allocator);
    }

    fn hash(self: *const HashMap, key: []const u8) usize {
        var h: u64 = 0;
        for (key) |c| h = h *% 31 + c;
        return @intCast(h % self.buckets.items.len);
    }

    pub fn put(self: *HashMap, key: []const u8, value: u32) !void {
        const idx = self.hash(key);
        var bucket = &self.buckets.items[idx];

        for (bucket.items) |*entry| {
            if (std.mem.eql(u8, entry.key, key)) {
                entry.value = value;
                return;
            }
        }

        try bucket.append(self.allocator, .{ .key = key, .value = value });
    }

    pub fn get(self: *const HashMap, key: []const u8) ?u32 {
        const idx = self.hash(key);
        const bucket = self.buckets.items[idx];

        for (bucket.items) |entry| {
            if (std.mem.eql(u8, entry.key, key)) {
                return entry.value;
            }
        }
        return null;
    }
};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};

    const allocator = gpa.allocator();

    var map = try HashMap.init(allocator, 100);
    defer map.deinit();

    try map.put("SHIT", 10);
    const shit = map.get("SHIT");

    std.debug.print("{}", .{shit.?});
}
