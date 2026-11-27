import Foundation

/// The OS side of hiding: hold an allow-list until it is invalidated.
/// The real one wraps macOS 27's private MenuBarClientCore; tests use FakeVisibility.
@MainActor
public protocol VisibilityBackend: AnyObject {
    var isAvailable: Bool { get }
    /// Starts holding the list. The returned token keeps it held until `invalidate`.
    func activate(_ bundles: [String]) async throws -> AnyObject
    func invalidate(_ token: AnyObject)
}

public enum HiderStatus: Equatable, Sendable {
    /// Nothing is held: every icon shows.
    case idle
    case holding([String])
    /// The private framework is missing or changed (an OS update).
    case unavailable
    case failed(String)
}

/// Holds at most one allow-list. A new list is activated before the old one
/// is invalidated, so icons never flicker back in between.
@MainActor
public final class Hider {
    public let backend: VisibilityBackend
    public private(set) var status: HiderStatus = .idle
    private var token: AnyObject?
    private var held: [String]?
    private var generation = 0

    public init(backend: VisibilityBackend) {
        self.backend = backend
    }

    /// Holds `bundles`, or nothing when nil. Returns the resulting status.
    @discardableResult
    public func apply(_ bundles: [String]?) async -> HiderStatus {
        var failed = false
        if case .failed = status { failed = true }
        // Already holding exactly this (or already holding nothing): no work.
        if !failed, bundles == held, (bundles == nil) == (token == nil) { return status }
        generation += 1
        let current = generation
        guard let bundles else {
            release()
            return status
        }
        guard backend.isAvailable else {
            release()
            status = .unavailable
            return status
        }
        do {
            let new = try await backend.activate(bundles)
            // A newer apply started while this one waited: drop this result.
            guard current == generation else {
                backend.invalidate(new)
                return status
            }
            if let old = token { backend.invalidate(old) }
            token = new
            held = bundles
            status = .holding(bundles)
        } catch {
            guard current == generation else { return status }
            release()
            status = .failed(error.localizedDescription)
        }
        return status
    }

    /// Activates the held list again, for when macOS may have dropped it
    /// (wake, display changes). The new assertion starts before the old one ends.
    @discardableResult
    public func reassert() async -> HiderStatus {
        guard let bundles = held, token != nil else { return status }
        held = nil  // makes apply treat the same list as new
        return await apply(bundles)
    }

    /// Lets go of the list: every icon comes back.
    public func release() {
        if let token { backend.invalidate(token) }
        token = nil
        held = nil
        status = .idle
    }
}

/// A backend for tests and the self-test: records every call, hides nothing.
@MainActor
public final class FakeVisibility: VisibilityBackend {
    public struct Failure: LocalizedError {
        public var errorDescription: String? { "The fake backend was told to fail." }
    }

    private final class Token {}

    public var isAvailable = true
    public var fails = false
    public private(set) var log: [String] = []
    public private(set) var live = 0
    public private(set) var lastActivated: [String]?

    public init() {}

    public func activate(_ bundles: [String]) async throws -> AnyObject {
        if fails { throw Failure() }
        live += 1
        lastActivated = bundles
        log.append("activate")
        return Token()
    }

    public func invalidate(_ token: AnyObject) {
        live -= 1
        log.append("invalidate")
    }
}
