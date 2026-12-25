import Foundation

/// One item in the serialized update execution queue (Updatest parity:
/// queued updates show progress and completion instead of silently waiting
/// behind the single-flight guard).
public struct UpdateQueueItem: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable {
        case app
        case homebrew
    }

    public enum State: String, Sendable {
        case queued
        case running
        case completed
        case failed
        case staged
    }

    public let id: String
    public let kind: Kind
    public let targetID: String
    public let name: String
    public var state: State
    public var message: String?
    public var updatedAt: Date

    public var isFinished: Bool {
        state == .completed || state == .failed || state == .staged
    }

    public init(
        id: String,
        kind: Kind,
        targetID: String,
        name: String,
        state: State = .queued,
        message: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.targetID = targetID
        self.name = name
        self.state = state
        self.message = message
        self.updatedAt = updatedAt
    }
}

/// Pure queue state: enqueue dedupes active items and replaces finished ones;
/// the worker always takes the first queued item in FIFO order.
public struct UpdateQueue: Sendable {
    public private(set) var items: [UpdateQueueItem]

    public init(items: [UpdateQueueItem] = []) {
        self.items = items
    }

    public var isEmpty: Bool { items.isEmpty }
    public var isRunning: Bool { items.contains { $0.state == .running } }
    public var nextQueued: UpdateQueueItem? { items.first { $0.state == .queued } }

    public mutating func enqueue(_ item: UpdateQueueItem) {
        items.removeAll { $0.id == item.id && $0.isFinished }
        guard !items.contains(where: { $0.id == item.id && !$0.isFinished }) else { return }
        items.append(item)
    }

    public mutating func markRunning(id: String, at date: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = .running
        items[index].updatedAt = date
    }

    public mutating func finish(
        id: String,
        state: UpdateQueueItem.State,
        message: String?,
        at date: Date = Date()
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = state
        items[index].message = message
        items[index].updatedAt = date
    }

    public mutating func clearFinished() {
        items.removeAll(where: \.isFinished)
    }
}
