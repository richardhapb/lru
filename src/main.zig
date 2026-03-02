const std = @import("std");

const Entry = struct { key: []const u8, value: u32 };

const HashMap = struct {
    buckets: std.ArrayList(std.ArrayList(Entry)),
    allocator: std.mem.Allocator,

    /// Store directly the items to avoid count it manually
    nitems: u32,
    max_load_percentage: u32 = 80,

    pub fn init(allocator: std.mem.Allocator) !HashMap {
        // Ensure at least one bucket exist
        var buckets = try std.ArrayList(std.ArrayList(Entry)).initCapacity(allocator, 1);
        buckets.addOneAssumeCapacity().* = try std.ArrayList(Entry).initCapacity(allocator, 1);

        return .{
            .buckets = buckets,
            .allocator = allocator,
            .nitems = 0,
        };
    }

    pub fn deinit(self: *HashMap) void {
        self.freeBuckets();
    }

    fn freeBuckets(self: *HashMap) void {
        for (self.buckets.items) |*bucket| {
            for (bucket.items) |entry| {
                self.allocator.free(entry.key);
            }
            bucket.deinit(self.allocator);
        }
        self.buckets.deinit(self.allocator);
    }

    fn hash(self: *const HashMap, key: []const u8) usize {
        var h: u64 = 0;
        for (key) |c| h = h *% 31 + c;
        return @intCast(h % self.buckets.items.len);
    }

    fn needsGrow(self: *const HashMap) bool {
        return self.nitems * 100 >= self.buckets.items.len * self.max_load_percentage;
    }

    fn grow(self: *HashMap) !void {
        const new_size = @max(self.buckets.items.len * 2, 4);

        // Allocate new buckets
        var new_buckets = try std.ArrayList(std.ArrayList(Entry)).initCapacity(self.allocator, new_size);
        for (0..new_size) |_| {
            new_buckets.appendAssumeCapacity(std.ArrayList(Entry){});
        }
        errdefer {
            for (new_buckets.items) |*b| b.deinit(self.allocator);
            new_buckets.deinit(self.allocator);
        }

        // Rehash: move entries to new buckets
        for (self.buckets.items) |*old_bucket| {
            for (old_bucket.items) |entry| {
                // Compute new bucket index
                var h: u64 = 0;
                for (entry.key) |c| h = h *% 31 + c;
                const new_idx = h % new_size;

                try new_buckets.items[new_idx].append(self.allocator, entry);
            }
            old_bucket.deinit(self.allocator);
        }

        // Replace old buckets, here we should not free be inner
        // items because they were reassigned
        self.buckets.deinit();
        self.buckets = new_buckets;
    }

    fn growIfNeeded(self: *HashMap) !void {
        if (self.needsGrow()) {
            try self.grow();
        }
    }

    pub fn put(self: *HashMap, key: []const u8, value: u32) !void {
        try self.growIfNeeded();

        const idx = self.hash(key);
        var bucket = &self.buckets.items[idx];

        for (bucket.items) |*entry| {
            if (std.mem.eql(u8, entry.key, key)) {
                entry.value = value;
                return;
            }
        }

        try bucket.append(self.allocator, .{ .key = try self.allocator.dupe(u8, key), .value = value });
        self.nitems += 1;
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

    pub fn delete(self: *HashMap, key: []const u8) void {
        const idx = self.hash(key);
        var bucket = &self.buckets.items[idx];

        for (bucket.items, 0..) |entry, i| {
            if (std.mem.eql(u8, entry.key, key)) {
                self.allocator.free(entry.key);

                _ = bucket.swapRemove(i);

                self.nitems -= 1;
                return;
            }
        }
    }
};

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};

    const allocator = gpa.allocator();

    var map = try HashMap.init(allocator);
    defer map.deinit();

    try map.put("hello", 10);
    map.delete("hello");

    try map.put("world", 80);

    const world = map.get("world");

    std.debug.print("{}", .{world.?});
}
