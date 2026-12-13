//
//  FixedProgressBar.swift
//  iina
//
//  Created by Hechen Li on 2025-09-18.
//  Copyright © 2025 lhc. All rights reserved.
//

/// A class to draw progress bars in the OSD manually since macOS 26 added animation to NSProgressIndicator
/// that can't be disabled.
class FixedProgressBar: NSView {
  private let paddingY: CGFloat = 4
  
  var doubleValue: Double = 0.5 {
    didSet {
      setNeedsDisplay(bounds)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSGraphicsContext.saveGraphicsState()

    NSColor.controlAccentColor.setFill()

    let boundRect = NSMakeRect(0, paddingY, bounds.width, bounds.height - 2 * paddingY)
    let progressRect = NSMakeRect(0, paddingY, bounds.width * doubleValue, bounds.height - 2 * paddingY)
    NSBezierPath(roundedRect: boundRect, xRadius: 3, yRadius: 3).addClip()
    NSBezierPath(rect: progressRect).fill()

    NSGraphicsContext.restoreGraphicsState()
  }
}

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
    // Cleedek: the accent colour from Settings > Interface, near-white by default. The OSC slider's own colours
    // are too faint to read directly over video.
    UIHelper.accentSelectionColor.setFill()
    NSRect(x: 0, y: 0, width: bounds.width * doubleValue.clamped(to: 0...1), height: bounds.height).fill()
  }

  /// Let clicks fall through to the video.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
