//
//  PlaySliderCell.swift
//  iina
//
//  Created by lhc on 25/7/16.
//  Copyright © 2016 lhc. All rights reserved.
//

import Cocoa

class PlaySliderCell: NSSliderCell {
  unowned var _playerCore: PlayerCore!
  var playerCore: PlayerCore {
    if let player = _playerCore { return player }

    let windowController = self.controlView!.window!.windowController
    let player = (windowController as! PlayerWindowController).player
    _playerCore = player
    return player
  }

  // Loop markers use the primary knob's metrics for positioning and sizing.
  // Read them from AppKit so they stay in sync with the native control style.
  var knobWidth: CGFloat { super.knobThickness }
  var knobHeight: CGFloat { super.knobThickness }
  var knobRadius: CGFloat { super.knobThickness / 2 }

  // Match the volume slider. The playback cell still draws chapters and cache
  // progress, while AppKit draws the native knob for the current macOS.
  private var barColorLeft = NSColor.volumeSliderBarLeft
  private var barColorRight = NSColor.volumeSliderBarRight

  var drawChapters = Preference.bool(for: .showChapterPos)

  var isPausedBeforeSeeking = false

  override func awakeFromNib() {
    minValue = 0
    maxValue = 100
  }

  // MARK:- Displaying the Cell

  override func drawBar(inside rect: NSRect, flipped: Bool) {
    let info = playerCore.info

    let slider = self.controlView as! NSSlider

    /// The position of the knob, rounded for cleaner drawing
    let knobPos : CGFloat = round(knobRect(flipped: flipped).origin.x);

    /// How far progressed the current video is, used for drawing the bar background
    var progress : CGFloat = 0;

    if info.isNetworkResource,
      info.cacheTime != 0,
      let duration = info.videoDuration,
      duration.second != 0 {
      let pos = Double(info.cacheTime) / Double(duration.second) * 100
      progress = round(rect.width * CGFloat(pos / (slider.maxValue - slider.minValue))) + 2;
    } else {
      progress = knobPos;
    }

    NSGraphicsContext.saveGraphicsState()
    let barRect: NSRect = rect
    let path = NSBezierPath(roundedRect: barRect, xRadius: OSCSliderStyle.barRadius, yRadius: OSCSliderStyle.barRadius)

    // draw chapters
    // add a rect for each chapter indicator line
    let chapterClip = NSBezierPath()
    if drawChapters {
      // When streaming if the audio stream is changed mpv will momentarily reset the video duration
      // to zero. Not useful to draw the chapter marks when the duration is unknown.
      if let totalSec = info.videoDuration?.second, totalSec != 0 {
        let chapters = info.chapters
        if chapters.count > 1 {
          for chapt in chapters[1...] {
            let chapPos = CGFloat(chapt.time.second) / CGFloat(totalSec) * barRect.width
            let rect = NSRect(x: chapPos - 0.5, y: barRect.origin.y, width: 1, height: barRect.height)
            chapterClip.append(NSBezierPath(rect: rect))
          }
        }
      }
    }

    // draw left
    let pathLeftRect : NSRect = NSMakeRect(barRect.origin.x, barRect.origin.y, progress, barRect.height)
    let clipL = NSBezierPath(rect: pathLeftRect)
    clipL.append(chapterClip.reversed)
    clipL.addClip()

    barColorLeft.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    // draw right
    NSGraphicsContext.saveGraphicsState()

    let pathRight = NSMakeRect(barRect.origin.x + progress, barRect.origin.y, barRect.width - progress, barRect.height)
    let clipR = NSBezierPath(rect: pathRight)
    clipR.append(chapterClip.reversed)
    clipR.addClip()

    barColorRight.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
  }

  // MARK:- Tracking the Mouse

  override func startTracking(at startPoint: NSPoint, in controlView: NSView) -> Bool {
    isPausedBeforeSeeking = playerCore.info.state == .paused
    let result = super.startTracking(at: startPoint, in: controlView)
    if result {
      playerCore.pause()
      playerCore.mainWindow.thumbnailPeekView.isHidden = true
    }
    return result
  }

  override func stopTracking(last lastPoint: NSPoint, current stopPoint: NSPoint, in controlView: NSView, mouseIsUp flag: Bool) {
    if !isPausedBeforeSeeking {
      playerCore.resume()
    }
    super.stopTracking(last: lastPoint, current: stopPoint, in: controlView, mouseIsUp: flag)
  }
}
