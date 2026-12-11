//
//  VolumeButton.swift
//  iina
//
//  Created by Hechen Li on 2026-07-04.
//  Copyright © 2026 lhc. All rights reserved.
//


class VolumeButton: NSView {
  let imageView: NSImageView
  weak var player: PlayerCore!

  var target: Any?
  var action: Selector?

  private var previousIcon: String?

  // Cleedek: like OSCButton, the icon turns white on hover. Only the main window enables it.
  var isHoverEnabled = false {
    didSet { applyHoverAppearance() }
  }
  private var hoverTrackingArea: NSTrackingArea?
  private var isPointerInside = false

  init(player: PlayerCore, target: Any? = nil, action: Selector? = nil) {
    self.target = target
    self.action = action
    self.player = player

    self.imageView = NSImageView()
    imageView.translatesAutoresizingMaskIntoConstraints = false
    imageView.imageScaling = .scaleProportionallyDown

    super.init(frame: .zero)

    translatesAutoresizingMaskIntoConstraints = false
    addSubview(imageView)
    imageView.padding(.all)
  }
  
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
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

  override func viewDidHide() {
    super.viewDidHide()
    isPointerInside = false
    applyHoverAppearance()
  }

  private func applyHoverAppearance() {
    imageView.contentTintColor = isPointerInside && isHoverEnabled ? .white : nil
  }

  override func mouseDown(with event: NSEvent) {
    guard let target, let action else { return }
    NSApp.sendAction(action, to: target, from: self)
  }

  func update() {
    let res = volumeIcon()
    guard let icon = res.image, res.name != previousIcon else { return }
    let useReplace = (previousIcon?.contains("slash") ?? false) || (res.name.contains("slash"))
    if #available(macOS 15.0, *), useReplace {
      imageView.setSymbolImage(icon, contentTransition: .replace.offUp)
    } else {
      imageView.image = icon
    }
    previousIcon = res.name
  }

  private func volumeIcon() -> (image: NSImage?, name: String) {
    guard let player, !player.info.isMuted else {
      let name = "speaker.slash.fill"
      return (.sf(name), name)
    }
    let volume = Int(player.info.volume)
    guard volume >= 0 else {
      return (nil, "")
    }
    let symbol = switch Int(player.info.volume) {
    case 0: "speaker.fill"
    case 1...33: "speaker.wave.1.fill"
    case 34...66: "speaker.wave.2.fill"
    default: "speaker.wave.3.fill"
    }
    let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
    return (.sf(symbol, withConfiguration: configuration), symbol)
  }
}
