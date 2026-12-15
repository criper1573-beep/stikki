import Foundation

/// Whether a mouse-down reaches a sticker, or a window above it.
///
/// The sticker panel ignores the mouse, so the window server does not report the sticker
/// as the hit. On an open desktop the hit is Finder's desktop window, which shares the
/// desktop-icon level with the sticker. The wallpaper behind the sticker is a different
/// window at a lower level; comparing those two window ids drops a real click.
///
/// A normal application window is level 0, above a desktop sticker, and does block.
/// Stay-on-top, stickers-above-windows, and peek raise the sticker above that level,
/// so a normal window under the raised sticker does not. Window levels are not changed here.
public enum StickerClick {
    public static func reaches(stickerWindowID: Int, stickerLevel: Int, topHit: Int, topHitLevel: Int) -> Bool {
        if stickerWindowID <= 0 { return false }
        if topHit == 0 || topHit == stickerWindowID { return true }
        return topHitLevel <= stickerLevel
    }
}
