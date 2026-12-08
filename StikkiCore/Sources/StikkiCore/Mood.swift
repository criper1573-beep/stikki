import Foundation

/// Values written to the Rive `mood` number input.
/// `alert` is reserved for a future Dock-badge reaction and is not produced here.
public enum Mood: Int, Equatable, Codable {
    case idle = 0
    case happy = 1
    case bored = 2
    case sleepy = 3
    case alert = 4
}

public struct MoodSample: Equatable {
    public var hovering: Bool
    /// `CGEventSource` idle time. Zero means the user just provided input.
    public var secondsSinceLastInput: Double
    /// `nil` when this sticker's app has never been opened.
    public var secondsSinceOwnAppOpened: Double?
    public var boredAfter: Double
    public var sleepyAfter: Double
    public var neglectedAfter: Double
    public var happyAfterLaunch: Double
    /// Dock badge on the bound app. Stays false when Accessibility is off, so mood never becomes `.alert` by accident.
    public var badgeActive: Bool
    /// The last attempt to open this sticker's target failed.
    public var launchFailed: Bool

    public init(
        hovering: Bool,
        secondsSinceLastInput: Double,
        secondsSinceOwnAppOpened: Double?,
        boredAfter: Double = 120,
        sleepyAfter: Double = 600,
        neglectedAfter: Double = 7_200,
        happyAfterLaunch: Double = 8,
        badgeActive: Bool = false,
        launchFailed: Bool = false
    ) {
        self.hovering = hovering
        self.secondsSinceLastInput = secondsSinceLastInput
        self.secondsSinceOwnAppOpened = secondsSinceOwnAppOpened
        self.boredAfter = boredAfter
        self.sleepyAfter = sleepyAfter
        self.neglectedAfter = neglectedAfter
        self.happyAfterLaunch = happyAfterLaunch
        self.badgeActive = badgeActive
        self.launchFailed = launchFailed
    }
}

public enum MoodMachine {
    /// Priority: hover or a just-opened app, then long idle, then shorter idle or neglect, otherwise idle.
    public static func mood(for sample: MoodSample) -> Mood {
        let sinceInput = max(0, sample.secondsSinceLastInput)
        let sinceOpen = sample.secondsSinceOwnAppOpened.map { max(0, $0) }
        if sample.launchFailed { return .alert }
        if sample.hovering { return .happy }
        if sample.badgeActive { return .alert }
        if let sinceOpen, sinceOpen <= max(0, sample.happyAfterLaunch) { return .happy }

        let boredAfter = max(0, sample.boredAfter)
        let sleepyAfter = max(boredAfter, sample.sleepyAfter)
        if sinceInput >= sleepyAfter { return .sleepy }

        let neglected = sinceOpen.map { $0 >= max(0, sample.neglectedAfter) } ?? true
        if sinceInput >= boredAfter || neglected { return .bored }
        return .idle
    }
}
