import Foundation
import CubbyKit
import MenuBarShim

/// The real hiding backend: macOS 27's assessment-mode allow-list.
final class NativeVisibility: VisibilityBackend {
    /// Carries the Objective-C assertion across the completion handler.
    private final class Box: @unchecked Sendable {
        let object: AnyObject
        init(_ object: AnyObject) { self.object = object }
    }

    var isAvailable: Bool { CBVisibilityIsAvailable() }

    func activate(_ bundles: [String]) async throws -> AnyObject {
        let box: Box = try await withCheckedThrowingContinuation { continuation in
            CBVisibilityActivate(bundles) { assertion, error in
                if let assertion {
                    continuation.resume(returning: Box(assertion as AnyObject))
                } else {
                    continuation.resume(throwing: error ?? CocoaError(.featureUnsupported))
                }
            }
        }
        return box.object
    }

    func invalidate(_ token: AnyObject) {
        CBVisibilityInvalidate(token)
    }
}
