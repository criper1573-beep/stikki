import Foundation

/// Whether a mouse-down reaches a sticker, or a window in front of it.
///
/// The sticker windows do not own the click. A global event monitor sees mouse-downs
/// that macOS already delivered to another application, and the figure mask only knows
/// that the cursor is over the character. A Finder window lying on that spot used to
/// open the sticker's folder.
///
/// `topHit` is the window a mouse-down at this point would hit, or `0` when nothing
/// would take it. `hitBelowSticker` is the same search started immediately behind the
/// sticker. Both follow the window server's z-order, so a sticker raised above other
/// windows (stay on top, stickers above windows, peek) stands in front of a normal window,
/// and a desktop sticker stands behind one. No window level is changed here.
public enum StickerClick {
    public static func reaches(stickerWindowID: Int, topHit: Int, hitBelowSticker: Int) -> Bool {
        if stickerWindowID <= 0 { return false }
        if topHit == 0 || topHit == stickerWindowID { return true }
        // The click landed on the window that is already behind the sticker
        // (the desktop under a figure the window server did not hit itself).
        return topHit == hitBelowSticker
    }
}
