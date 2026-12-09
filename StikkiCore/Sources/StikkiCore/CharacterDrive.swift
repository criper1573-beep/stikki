import Foundation

/// One frame written into a character: look, hover, mood, and a one-shot click.
/// `click` is true only on the frame that must fire the Rive trigger and the SVG squash.
public struct CharacterDrive: Equatable {
    public var look: LookVector
    public var hovering: Bool
    public var mood: Mood
    public var click: Bool

    public init(look: LookVector, hovering: Bool, mood: Mood, click: Bool) {
        self.look = look
        self.hovering = hovering
        self.mood = mood
        self.click = click
    }
}

public enum StickerCue {
    /// A tap (mouse-up without a drag, or `stikki://tap`) opens the target and pulses click once.
    public static func tap(look: LookVector) -> CharacterDrive {
        CharacterDrive(look: look, hovering: true, mood: .happy, click: true)
    }
}
