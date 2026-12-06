import Foundation

/// Future Dock-badge source. The prototype ships only the no-op observer.
/// An implementation may read `AXStatusLabel` later; this module does not.
public protocol BadgeObserving: AnyObject {
    var onBadgeCount: ((String, Int) -> Void)? { get set }
    func start()
    func stop()
}

public final class UnimplementedBadgeObserver: BadgeObserving {
    public var onBadgeCount: ((String, Int) -> Void)?

    public init() {}

    public func start() {}

    public func stop() {}
}
