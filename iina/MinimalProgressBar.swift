//
//  MinimalProgressBar.swift
//  iina
//

/// The thin playback progress line shown along the bottom edge of the window when the on screen controller layout is
/// set to minimal. It only displays the position; it does not take mouse clicks.
class MinimalProgressBar: NSView {
  static let height: CGFloat = 4

  /// Playback position from `0` to `1`.
  var doubleValue: Double = 0 {
    didSet {
      guard doubleValue != oldValue else { return }
      needsDisplay = true
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.black.withAlphaComponent(0.35).setFill()
    bounds.fill()
    // The same color as the progress bars in the OSD.
    NSColor.controlAccentColor.setFill()
    NSRect(x: 0, y: 0, width: bounds.width * doubleValue.clamped(to: 0...1), height: bounds.height).fill()
  }

  /// Let clicks fall through to the video.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
