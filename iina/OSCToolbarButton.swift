//
//  OSCToolbarButton.swift
//  iina
//
//  Created by Matt Svoboda on 11/6/22.
//  Copyright © 2022 lhc. All rights reserved.
//

import Cocoa

/// A borderless OSC button whose template icon becomes white on hover.
final class OSCButton: NSButton {
  private var hoverTrackingArea: NSTrackingArea?
  private var restingTintColor: NSColor?
  private var isPointerInside = false

  /// Off for buttons shared with the mini player, whose light background would hide a white icon.
  var isHoverEnabled = true {
    didSet { applyHoverAppearance() }
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configureHoverAppearance()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
  }

  override func awakeFromNib() {
    super.awakeFromNib()
    configureHoverAppearance()
  }

  private func configureHoverAppearance() {
    restingTintColor = contentTintColor
    applyHoverAppearance()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let hoverTrackingArea {
      removeTrackingArea(hoverTrackingArea)
    }
    let trackingArea = NSTrackingArea(
      rect: bounds,
      options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(trackingArea)
    hoverTrackingArea = trackingArea
  }

  override func mouseEntered(with event: NSEvent) {
    isPointerInside = true
    applyHoverAppearance()
  }

  override func mouseExited(with event: NSEvent) {
    isPointerInside = false
    applyHoverAppearance()
  }

  override var isEnabled: Bool {
    didSet { applyHoverAppearance() }
  }

  override func viewDidHide() {
    super.viewDidHide()
    isPointerInside = false
    applyHoverAppearance()
  }

  private func applyHoverAppearance() {
    let isHovering = isPointerInside && isEnabled && isHoverEnabled
    contentTintColor = isHovering ? .white : restingTintColor
  }
}

/// The speed value shown next to an OSC speed button. It remains compact while
/// advertising its secondary action: hover reveals reset, and clicking restores
/// normal 1x playback.
final class OSCPlaybackSpeedLabel: NSTextField {
  private static let badgeCornerRadius: CGFloat = 6

  private var hoverTrackingArea: NSTrackingArea?
  private var displayedSpeed = ""
  private var isPointerInside = false
  private lazy var resetIcon: NSAttributedString? = {
    guard let symbol = NSImage(
      systemSymbolName: "arrow.counterclockwise",
      accessibilityDescription: toolTip
    )?.withSymbolConfiguration(.init(pointSize: 15, weight: .medium)) else {
      return nil
    }
    let attachment = NSTextAttachment()
    attachment.image = symbol.tinted(.white)
    let icon = NSMutableAttributedString(attachment: attachment)
    let paragraphStyle = NSMutableParagraphStyle()
    paragraphStyle.alignment = alignment
    icon.addAttributes([
      .baselineOffset: -2,
      .paragraphStyle: paragraphStyle
    ], range: NSRange(location: 0, length: icon.length))
    return icon
  }()

  var speedValue: String {
    get { displayedSpeed }
    set {
      displayedSpeed = newValue
      if !isPointerInside {
        super.stringValue = newValue
        applySpeedTypography()
      }
    }
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configure()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
  }

  override func awakeFromNib() {
    super.awakeFromNib()
    configure()
  }

  private func configure() {
    displayedSpeed = stringValue
    alignment = .center
    isEditable = false
    isSelectable = false
    isBezeled = false
    drawsBackground = false
    alphaValue = 1
    wantsLayer = true
    layer?.cornerRadius = Self.badgeCornerRadius
    layer?.cornerCurve = .continuous
    applySpeedTypography()
    needsDisplay = true
    toolTip = NSLocalizedString("quicksetting.reset_speed", comment: "Reset speed to 1x")
    setAccessibilityRole(.button)
    setAccessibilityLabel(toolTip)
  }

  override var wantsUpdateLayer: Bool { true }

  override func updateLayer() {
    super.updateLayer()
    let opacity: CGFloat = isPointerInside ? 0.16 : 0.09
    layer?.backgroundColor = NSColor.white.withAlphaComponent(opacity).cgColor
    layer?.cornerRadius = Self.badgeCornerRadius
    layer?.cornerCurve = .continuous
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let hoverTrackingArea {
      removeTrackingArea(hoverTrackingArea)
    }
    let trackingArea = NSTrackingArea(
      rect: bounds,
      options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(trackingArea)
    hoverTrackingArea = trackingArea
  }

  override func mouseEntered(with event: NSEvent) {
    isPointerInside = true
    if let resetIcon {
      super.attributedStringValue = resetIcon
    } else {
      super.stringValue = "↺"
      font = .systemFont(ofSize: 16, weight: .medium)
    }
    needsDisplay = true
  }

  override func mouseExited(with event: NSEvent) {
    restoreSpeedAppearance()
  }

  override func mouseDown(with event: NSEvent) {
    guard isEnabled, let action else { return }
    NSApp.sendAction(action, to: target, from: self)
  }

  override func viewDidHide() {
    super.viewDidHide()
    restoreSpeedAppearance()
  }

  private func restoreSpeedAppearance() {
    isPointerInside = false
    super.stringValue = displayedSpeed
    applySpeedTypography()
    needsDisplay = true
  }

  /// Keep the common fast-forward values prominent while still fitting long slow-motion values
  /// into the same compact badge.
  private func applySpeedTypography() {
    let pointSize: CGFloat
    switch displayedSpeed.count {
    case ...2: pointSize = 12
    case 3: pointSize = 9.5
    default: pointSize = 9
    }
    font = .systemFont(ofSize: pointSize, weight: .semibold)
    textColor = .white.withAlphaComponent(0.82)
  }
}

// Not elegant. Just a place to stick common code so that it won't be duplicated
class OSCToolbarButton {
  
  /// - Parameters:
  ///   - reducedWidth: For the current OSC design, the width need to be compressed when there are five buttons in the floating OSC
  static func setStyle(of toolbarButton: NSButton, buttonType: Preference.ToolBarButton, reducedWidth: Bool = false) {
    toolbarButton.translatesAutoresizingMaskIntoConstraints = false
    toolbarButton.bezelStyle = .regularSquare
    toolbarButton.image = buttonType.image()
    toolbarButton.isBordered = false
    toolbarButton.tag = buttonType.rawValue
    toolbarButton.refusesFirstResponder = true
    toolbarButton.toolTip = buttonType.localizedDescription()
    let buttonHeight = Preference.ToolBarButton.frameSize
    let buttonWidth = reducedWidth ? Preference.ToolBarButton.compactFrameWidth : Preference.ToolBarButton.frameSize
    toolbarButton.size(width: buttonWidth, height: buttonHeight)
  }

  static func buildDragItem(from toolbarButton: NSButton, pasteboardWriter: NSPasteboardWriting,
                            buttonType: Preference.ToolBarButton) -> NSDraggingItem? {
    // seems to be the only reliable way to get image size
    guard let imageSize = toolbarButton.image?.representations[at: 0]?.size else { return nil }

    let dragItem = NSDraggingItem(pasteboardWriter: pasteboardWriter)
    let iconSize = Preference.ToolBarButton.frameSize
    // Image is centered in frame, and frame has 0px offset from left & bottom of superview
    let dragOrigin = CGPoint(x: (iconSize - imageSize.width) / 2, y: (iconSize - imageSize.height) / 2)
    dragItem.draggingFrame = NSRect(origin: dragOrigin, size: imageSize)
    Logger.log("Dragging from AvailableItemsView: \(dragItem.draggingFrame) (imageSize: \(imageSize))")
    dragItem.imageComponentsProvider = {
      let imageComponent = NSDraggingImageComponent(key: .icon)
      let image = buttonType.image().tinted(.textColor)
      imageComponent.contents = image
      imageComponent.frame = NSRect(origin: .zero, size: imageSize)
      return [imageComponent]
    }

    return dragItem
  }
}
