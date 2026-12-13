//
//  SettingsPageUI.swift
//  iina
//
//  Created by Hechen Li on 6/13/25.
//  Copyright © 2025 lhc. All rights reserved.
//

fileprivate let ui = SettingsUIHelper.sharedUI

class SettingsPageUI: SettingsPage {
  private lazy var windowInitialSizeView: WindowInitialSizeView = WindowInitialSizeView(geometryBindings: geometryBindings)
  private lazy var windowInitialPositionView: WindowInitialPositionView = WindowInitialPositionView(geometryBindings: geometryBindings)
  private lazy var resizeWindowView: ResizeWindowView = ResizeWindowView()
  private lazy var oscLayoutView: OSCLayoutView = OSCLayoutView()
  private lazy var oscToolbarView: OSCToolbarView = OSCToolbarView()

  private lazy var geometryBindings = GeometryBindings()

  override var identifier: String {
    "ui"
  }

  override var title: String {
    return NSLocalizedString("preference.ui", comment: "UI")
  }

  override var image: NSImage {
    return .sf("macwindow", withConfiguration: symbolConfiguration)!
  }

  override var localizationTable: String {
    "SettingsUILocalizable"
  }

  override var helpInfo: String? {
    ui.localized("more_ui_settings")
  }

  override func pageLoaded() {
    geometryBindings.updateControls()
  }

  override func content() -> [SettingsSection] {
    return sections {
      sectionAppearance()
      sectionWindow()
      sectionOSC()
      sectionOSD()
      sectionThumbnail()
      sectionPIP()
      sectionAccessibility()
    }
  }

  private func sectionAppearance() -> SettingsSection {
    return section {
      SettingsList(title: .text_Appearance) {
        SettingsItem.PopupButton()
          .image(name: "moonphase.first.quarter")
          .bindTo(.themeMaterial, ofType: Preference.Theme.self)
        if #available(macOS 26.0, *) { 
          SettingsItem.General(title: .general("sidebar.liquid_glass"))
            .image(name: ["capsule.on.rectangle.liquid.glass", "liquid.glass"])
            .withExpandingDetailView {
              SettingsItem.Switch(title: .text_OnScreenDisplay)
                .bindTo(.useLiquidGlassOSD)
              SettingsItem.Switch(title: .text_OnScreenController)
                .bindTo(.useLiquidGlassOSC)
              SettingsItem.Switch(title: .general("sidebar.sidebar"))
                .bindTo(.useLiquidGlassSidebar)
            }
        }
        // Cleedek: colour of selected states across the app.
        SettingsItem.General(title: .general("settings.accent_color"))
          .image(name: "paintpalette")
          .withValueView(AccentColorPicker())
        SettingsItem.Switch(title: .general("sidebar.compact_interface"))
          .image(name: "rectangle.grid.3x2.fill")
          .bindTo(.compactUI)
      }
    }
  }

  private func sectionWindow() -> SettingsSection {
    return section {
      SettingsList(title: .text_Window) {
        SettingsItem.Switch(title: .text_InitialWindowSize)
          .image(name: "custom.arrow.up.left.and.down.right.and.arrow.up.right.and.down.left.rectangle")
          .withExpandingDetailView(windowInitialSizeView)
          .bindToCustom {
            self.geometryBindings.initControl(\.windowSizeSwitch, $0)
          }
          .bindExpandableView()
        SettingsItem.Switch(title: .text_InitialWindowPosition)
          .image(name: "arrow.up.and.down.and.arrow.left.and.right")
          .withExpandingDetailView(windowInitialPositionView)
          .bindToCustom {
            self.geometryBindings.initControl(\.windowPosSwitch, $0)
          }
          .bindExpandableView()
      }

      SettingsList {
        SettingsItem.PopupButton()
          .image(name: "arrow.up.left.bottomright.rectangle")
          .bindTo(.resizeWindowOption, ofType: Preference.ResizeWindowOption.self)
          .withDetailView(resizeWindowView)
      }

      SettingsList {
        SettingsItem.Switch()
          .image(name: "desktopcomputer")
          .bindTo(.usePhysicalResolution)
      }

      SettingsList {
        SettingsItem.Switch()
          .image(name: "square.2.layers.3d.top.filled")
          .bindTo(.alwaysFloatOnTop)
        SettingsItem.Switch()
          .image(name: "pin.square")
          .bindTo(.alwaysShowOnTopIcon)
      }
    }
  }

  private func sectionOSC() -> SettingsSection {
    return section {
      SettingsList(title: .text_OnScreenController) {
        SettingsItem.General(title: .text_Layout)
          .image(name: "menubar.dock.rectangle")
          .withDetailView(oscLayoutView)
        SettingsItem.General(title: .text_Toolbar)
          .image(name: "ellipsis.rectangle")
          .withDetailView(oscToolbarView)
      }

      SettingsList() {
        SettingsItem.PopupButton()
          .image(name: "forward.fill")
          .bindTo(.arrowButtonAction, ofType: Preference.ArrowButtonAction.self)
        SettingsItem.SwitchWithInput()
          .image(name: "timer")
          .labelKey(.controlBarAutoHideTimeout)
          .bindInputTo(.controlBarAutoHideTimeout)
          .bindSwitchTo(.enableControlBarAutoHide)
          .range(0...Double(Int.max), allowsFloats: true)
          .trailingLabel(.text_s)
      }

      SettingsList {
        SettingsItem.Switch()
          .image(name: "arrow.right.and.line.vertical.and.arrow.left")
          .bindTo(.controlBarStickToCenter)
        SettingsItem.Switch()
          .image(name: "ruler")
          .bindTo(.showChapterPos)
        SettingsItem.Switch()
          .image(name: "slider.horizontal.below.square.and.square.filled")
          .bindTo(.showRemainingTime)
          .withDetailView {
            SettingsItem.Switch()
              .bindTo(.scaleRemainingTime)
          }
        SettingsItem.Switch()
          .image(name: "custom.computermouse.slash")
          .bindTo(.disablePlaySliderScrolling)
        SettingsItem.Switch()
          .bindTo(.disableVolumeSliderScrolling)
      }
    }
  }

  private func sectionOSD() -> SettingsSection {
    return section {
      SettingsList(title: .text_OnScreenDisplay) {
        SettingsItem.Switch()
          .image(name: ["inset.filled.topleft.rectangle", "app.badge"])
          .bindTo(.enableOSD)
        SettingsItem.General(title: .text_SuppressMessagesFor)
          .withExpandingDetailView {
            SettingsItem.Switch()
              .bindTo(.disableOSDFileStartMsg)
            SettingsItem.Switch()
              .bindTo(.disableOSDPauseResumeMsgs)
            SettingsItem.Switch()
              .bindTo(.disableOSDSeekMsg)
            SettingsItem.Switch()
              .bindTo(.disableOSDSpeedMsg)
          }
      }

      SettingsList() {
        SettingsItem.Input(title: .controlBarAutoHideTimeoutLabel)
          .image(name: "timer")
          .bindTo(.osdAutoHideTimeout)
          .range(0...Double(Int.max), allowsFloats: true)
          .trailingLabel(.text_s)
        SettingsItem.Input()
          .image(name: "textformat.size")
          .bindTo(.osdTextSize)
          .range(1...500)
          .trailingLabel(.text_pt)
        SettingsItem.Switch()
          .image(name: "info.bubble")
          .bindTo(.displayTimeAndBatteryInFullScreen)
      }
    }
  }

  private func sectionThumbnail() -> SettingsSection {
    return section {
      SettingsList(title: .text_ThumbnailPreview) {
        SettingsItem.Switch()
          .image(name: "custom.photo.bubble.left")
          .bindTo(.enableThumbnailPreview)
          .withDetailView {
            SettingsItem.Input()
              .bindTo(.maxThumbnailPreviewCacheSize)
              .range(0...Double(Int.max))
              .trailingLabel(.text_MB)
            SettingsItem.Switch()
              .bindTo(.enableThumbnailForRemoteFiles)
            SettingsItem.Input()
              .bindTo(.thumbnailWidth)
              .range(1...2000)
              .trailingLabel(.text_pt)
              .hasDescription()
          }
      }
    }
  }

  private func sectionPIP() -> SettingsSection {
    return section {
      SettingsList(title: .text_PictureinnPicture) {
        SettingsItem.General(title: .text_WhenEnteringPIP)
          .image(name: "pip.enter")
          .withDetailView {
            SettingsItem.PopupButton()
              .bindTo(.windowBehaviorWhenPip, ofType: Preference.WindowBehaviorWhenPip.self)
            SettingsItem.Switch()
              .bindTo(.pauseWhenPip)
          }
        SettingsItem.Switch()
          .image(name: "pip.swap")
          .bindTo(.togglePipByMinimizingWindow)
          .withDetailView {
            SettingsItem.Switch()
              .bindTo(.togglePipByMinimizingWindowForVideoOnly)
          }
      }
    }
  }

  private func sectionAccessibility() -> SettingsSection {
    return section {
      SettingsList(title: .text_Accessibility) {
        SettingsItem.Switch()
          .image(name: "accessibility")
          .bindTo(.disableAnimations)
          .hasDescription()
          .withHelpLink(AppData.disableAnimationsHelpLink)
      }
    }
  }
}


fileprivate let SizeWidthTag = 0
fileprivate let SizeHeightTag = 1
fileprivate let UnitPointTag = 0
fileprivate let UnitPercentTag = 1
fileprivate let SideLeftTag = 0
fileprivate let SideRightTag = 1
fileprivate let SideTopTag = 0
fileprivate let SideBottomTag = 1


fileprivate class GeometryBindings: NSObject {
  private let key = Preference.Key.initialWindowSizePosition
  private let prefObserver = Preference.Observer()

  var windowSizeSwitch: SettingsItem.Switch!
  var windowSizeSide: NSPopUpButton!
  var windowSizeValue: NSTextField!
  var windowSizeUnit: NSPopUpButton!

  var windowPosSwitch: SettingsItem.Switch!
  var windowPosXAnchor: NSPopUpButton!
  var windowPosXOffset: NSTextField!
  var windowPosXUnit: NSPopUpButton!
  var windowPosYAnchor: NSPopUpButton!
  var windowPosYOffset: NSTextField!
  var windowPosYUnit: NSPopUpButton!

  override init() {
    super.init()
    prefObserver.add(key) { [unowned self] _ in
      updateControls()
    }
  }

  func initControl<T>(_ keyPath: ReferenceWritableKeyPath<GeometryBindings, T?>, _ value: T) {
    self[keyPath: keyPath] = value
    if let value = value as? SettingsItem.Switch {
      value.stateChangeCallback = { [weak self] _ in
        self?.updateGeometry(value)
      }
    } else if let value = value as? NSControl {
      value.target = self
      value.action = #selector(updateGeometry(_:))
    }
  }

  @objc func updateGeometry(_ sender: AnyObject) {
    var geometry = ""
    if windowSizeSwitch.nsSwitch.state == .on {
      geometry += windowSizeSide.selectedTag() == SizeWidthTag ? "" : "x"
      geometry += windowSizeValue.stringValue
      geometry += windowSizeUnit.selectedTag() == UnitPointTag ? "" : "%"
    }
    if windowPosSwitch.nsSwitch.state == .on {
      geometry += windowPosXAnchor.selectedTag() == SideLeftTag ? "+" : "-"
      geometry += windowPosXOffset.stringValue
      geometry += windowPosXUnit.selectedTag() == UnitPointTag ? "" : "%"
      geometry += windowPosYAnchor.selectedTag() == SideBottomTag ? "+" : "-"
      geometry += windowPosYOffset.stringValue
      geometry += windowPosYUnit.selectedTag() == UnitPointTag ? "" : "%"
    }
    Preference.set(geometry, for: .initialWindowSizePosition)
  }

  func updateControls() {
    let geometryString = Preference.string(for: .initialWindowSizePosition) ?? ""
    if let geometry = GeometryDef.parse(geometryString) {
      // size
      if let h = geometry.h {
        windowSizeSwitch.setIsOn(true)
        windowSizeSide.selectItem(withTag: SizeHeightTag)
        let isPercent = h.hasSuffix("%")
        windowSizeUnit.selectItem(withTag: isPercent ? UnitPercentTag : UnitPointTag)
        windowSizeValue.stringValue = isPercent ? String(h.dropLast()) : h
      } else if let w = geometry.w {
        windowSizeSwitch.setIsOn(true)
        windowSizeSide.selectItem(withTag: SizeWidthTag)
        let isPercent = w.hasSuffix("%")
        windowSizeUnit.selectItem(withTag: isPercent ? UnitPercentTag : UnitPointTag)
        windowSizeValue.stringValue = isPercent ? String(w.dropLast()) : w
      } else {
        windowSizeSwitch.setIsOn(false)
      }
      // position
      if let x = geometry.x, let xSign = geometry.xSign, let y = geometry.y, let ySign = geometry.ySign {
        windowPosSwitch.setIsOn(true)
        let xIsPercent = x.hasSuffix("%")
        windowPosXAnchor.selectItem(withTag: xSign == "+" ? SideLeftTag : SideRightTag)
        windowPosXOffset.stringValue = xIsPercent ? String(x.dropLast()) : x
        windowPosXUnit.selectItem(withTag: xIsPercent ? UnitPercentTag : UnitPointTag)
        let yIsPercent = y.hasSuffix("%")
        windowPosYAnchor.selectItem(withTag: ySign == "+" ? SideBottomTag : SideTopTag)
        windowPosYOffset.stringValue = yIsPercent ? String(y.dropLast()) : y
        windowPosYUnit.selectItem(withTag: yIsPercent ? UnitPercentTag : UnitPointTag)
      } else {
        windowPosSwitch.setIsOn(false)
      }
    } else {
      windowSizeSwitch.setIsOn(false)
      windowPosSwitch.setIsOn(false)
    }
  }
}


fileprivate class WindowInitialSizeView: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()
  let container: NSView
  let view: NSStackView

  lazy var popupButtonDim: NSPopUpButton = ui.popupButton([
    (.text_Width, 0), (.text_Height, 1)
  ])

  lazy var popupButtonUnit: NSPopUpButton = ui.popupButton([
    (.text_point, 0), (.text_ofScreen, 1)
  ])

  lazy var textField: NSTextField = ui.textInput(value: "1280", width: 64)

  init(geometryBindings: GeometryBindings) {
    self.container = NSView()
    self.view = NSStackView()
    self.view.translatesAutoresizingMaskIntoConstraints = false
    self.view.orientation = .horizontal
    self.view.alignment = .firstBaseline

    view.addArrangedSubview(popupButtonDim)
    view.addArrangedSubview(textField)
    view.addArrangedSubview(popupButtonUnit)

    geometryBindings.initControl(\.windowSizeSide, popupButtonDim)
    geometryBindings.initControl(\.windowSizeValue, textField)
    geometryBindings.initControl(\.windowSizeUnit, popupButtonUnit)

    container.addSubview(view)
    view.padding(.bottom(8), .top(0), .leading(SettingsSubList.indent), .trailing(0))
  }

  func makeView() -> NSView {
    return container
  }
}


fileprivate class WindowInitialPositionView: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()
  let container: NSView
  let view: NSStackView

  lazy var popupButtonXPos: NSPopUpButton = ui.popupButton([
    (.text_top, 0), (.text_bottom, 1)
  ])

  lazy var popupButtonYPos: NSPopUpButton = ui.popupButton([
    (.text_left, 0), (.text_right, 1)
  ])

  lazy var popupButtonXUnit: NSPopUpButton = ui.popupButton([
    (.text_point, 0), (.text_ofScreen, 1)
  ])

  lazy var popupButtonYUnit: NSPopUpButton = ui.popupButton([
    (.text_point, 0), (.text_ofScreen, 1)
  ])

  lazy var textFieldX: NSTextField = ui.textInput(value: "20", width: 64)

  lazy var textFieldY: NSTextField = ui.textInput(value: "20", width: 64)

  init(geometryBindings: GeometryBindings) {
    self.container = NSView()
    self.view = NSStackView()
    self.view.translatesAutoresizingMaskIntoConstraints = false
    self.view.orientation = .vertical
    self.view.alignment = .leading

    view.addArrangedSubview(
      ui.hStack(align: .firstBaseline, ui.image("arrow.left.to.line"), ui.smallLabel(bindTo: .text_XOffset), textFieldX, popupButtonXUnit)
    )
    view.addArrangedSubview(
      ui.hStack(align: .firstBaseline, ui.space(width: 16), ui.smallLabel(bindTo: .text_toThe), popupButtonXPos, ui.smallLabel(bindTo: .text_sideOfTheScreen))
    )
    view.addArrangedSubview(
      ui.hStack(align: .firstBaseline, ui.image("arrow.up.to.line"), ui.smallLabel(bindTo: .text_YOffset), textFieldY, popupButtonYUnit)
    )
    view.addArrangedSubview(
      ui.hStack(align: .firstBaseline, ui.space(width: 16), ui.smallLabel(bindTo: .text_toThe), popupButtonYPos, ui.smallLabel(bindTo: .text_sideOfTheScreen))
    )

    container.addSubview(view)
    view.padding(.bottom(8), .top(0), .leading(SettingsSubList.indent), .trailing(0))

    geometryBindings.initControl(\.windowPosXAnchor, popupButtonXPos)
    geometryBindings.initControl(\.windowPosXUnit, popupButtonXUnit)
    geometryBindings.initControl(\.windowPosXOffset, textFieldX)
    geometryBindings.initControl(\.windowPosYAnchor, popupButtonYPos)
    geometryBindings.initControl(\.windowPosYUnit, popupButtonYUnit)
    geometryBindings.initControl(\.windowPosYOffset, textFieldY)
  }

  func makeView() -> NSView {
    return container
  }
}


fileprivate class ResizeWindowView: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()

  let view: NSView

  init() {
    self.view = NSView()
    let buttons = ui.radioGroup(.resizeWindowTiming, size: .regular, [
      (.text_AlwaysWhenPlaying, 0), (.text_WhenMediaIsOpenedManually, 1), (.text_DoNotResize, 2)
    ])

    buttons.forEach {
      view.addSubview($0)
      $0.padding(.leading(20))
    }
    SettingsUIHelper.vEquallySpaced(buttons, 8, top: 0, bottom: 12)
  }

  func makeView() -> NSView {
    return view
  }
}


fileprivate class OSCLayoutView: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()

  let view: NSView
  let imageViews: [NSImageView]

  init() {
    self.view = NSView()
    let container = NSView()
    container.translatesAutoresizingMaskIntoConstraints = false

    self.imageViews = [
      NSImageView(image: .sf("osc_float_figure")!),
      NSImageView(image: .sf("osc_top_figure")!),
      NSImageView(image: .sf("osc_bottom_figure")!),
      NSImageView(image: .sf("osc_minimal_figure")!),
    ]

    imageViews.forEach { iv in
      iv.wantsLayer = true
      iv.layer?.borderWidth = 2.0
      iv.layer?.borderColor = NSColor.separatorColor.cgColor
      iv.layer?.cornerRadius = 6.0
      iv.layer?.masksToBounds = true
      iv.translatesAutoresizingMaskIntoConstraints = false
      container.addSubview(iv)
      // Four previews in the width three used to take (each was 480 * 0.22 wide).
      iv.padding(.top(4)).size(width: 480 * 0.16, height: 270 * 0.16)
    }
    SettingsUIHelper.hEquallySpaced(imageViews, 8, leading: SettingsSubList.indent, trailing: 8)

    let buttons = ui.radioGroup(.oscPosition, size: .regular, [
      (.oscPositionItem0, 0), (.oscPositionItem1, 1), (.oscPositionItem2, 2), (.oscPositionItem3, 3)
    ])

    for (i, btn) in buttons.enumerated() {
      container.addSubview(btn)
      btn.spacing(.top(8), to: imageViews[i]).padding(.bottom(12))
        .center(.x, with: imageViews[i])
    }

    view.addSubview(container)
    container.padding(.vertical).center(.x)
  }

  func makeView() -> NSView {
    return view
  }
}


private class OSCToolbarView: SettingsContainer {
  lazy var itemID = SettingsContainerUUID.next()

  let view: NSView
  let oscToolbarStackView: NSStackView
  let customizeButton: NSButton
  private let toolbarSettingsSheetController = PrefOSCToolbarSettingsSheetController()

  init() {
    self.view = NSView()
    self.oscToolbarStackView = NSStackView()
    self.customizeButton = NSButton(title: ui.localized(.text_Customize), target: nil, action: nil)
  }

  private func updateOSCToolbarButtons() {
    oscToolbarStackView.views.forEach { oscToolbarStackView.removeView($0) }
    for buttonType in PrefOSCToolbarSettingsSheetController.oscToolbarButtons {
      let button = NSButton()
      OSCToolbarButton.setStyle(of: button, buttonType: buttonType)
      oscToolbarStackView.addView(button, in: .trailing)
      // Button is actually disabled so that its mouseDown goes to its superview instead
      button.isEnabled = false
      // But don't gray it out
      (button.cell! as! NSButtonCell).imageDimsWhenDisabled = false
    }
  }

  @objc func customizeOSCToolbarAction(_ sender: NSButton!) {
    toolbarSettingsSheetController.currentItemsView?.initItems(fromItems: PrefOSCToolbarSettingsSheetController.oscToolbarButtons)
    toolbarSettingsSheetController.currentButtonTypes = PrefOSCToolbarSettingsSheetController.oscToolbarButtons
    view.window?.beginSheet(toolbarSettingsSheetController.window!) { response in
      guard response == .OK else { return }
      let newItems = self.toolbarSettingsSheetController.currentButtonTypes
      let array = newItems.map { $0.rawValue }
      Preference.set(array, for: .controlBarToolbarButtons)
      self.updateOSCToolbarButtons()
    }
  }

  func makeView() -> NSView {
    let container = NSView()
    container.translatesAutoresizingMaskIntoConstraints = false

    oscToolbarStackView.translatesAutoresizingMaskIntoConstraints = false
    oscToolbarStackView.orientation = .horizontal
    oscToolbarStackView.distribution = .gravityAreas
    oscToolbarStackView.spacing = 0

    let box = NSBox()
    box.translatesAutoresizingMaskIntoConstraints = false
    box.boxType = .primary
    box.titlePosition = .noTitle
    box.contentViewMargins = .zero
    box.addSubview(oscToolbarStackView)
    oscToolbarStackView.padding(.vertical, .leading(greaterThan: 0), .trailing(0))
    container.addSubview(box)
    box.padding(.top, .bottom(8))
    box.widthAnchor
      .constraint(equalTo: box.heightAnchor, multiplier: 5).isActive = true

    customizeButton.target = self
    customizeButton.action = #selector(customizeOSCToolbarAction(_:))
    customizeButton.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(customizeButton)
    customizeButton.center(.y, with: box)
    SettingsUIHelper.hEquallySpaced([box, customizeButton], 8, leading: SettingsSubList.indent, trailing: 8)

    view.addSubview(container)
    container.padding(.vertical).center(.x)
    updateOSCToolbarButtons()
    return view
  }
}


// MARK: - Accent colour

/// Cleedek: a row of round colour swatches, like the accent colour picker in macOS System Settings.
fileprivate class AccentColorPicker: NSStackView {
  private var swatches: [AccentColorSwatch] = []

  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    orientation = .horizontal
    spacing = 7
    for choice in AccentColorChoice.allCases {
      let swatch = AccentColorSwatch(choice: choice, target: self, action: #selector(pick(_:)))
      swatches.append(swatch)
      addArrangedSubview(swatch)
    }
    refresh()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  @objc private func pick(_ sender: AccentColorSwatch) {
    Preference.set(sender.choice.rawValue, for: .accentColor)
    AccentColorChoice.applyToAppKit()
    NotificationCenter.default.post(name: .iinaAccentColorChanged, object: nil)
    refresh()
  }

  private func refresh() {
    let current = AccentColorChoice.current
    swatches.forEach { $0.isSelected = $0.choice == current }
  }
}

fileprivate class AccentColorSwatch: NSButton {
  let choice: AccentColorChoice

  var isSelected = false {
    didSet {
      needsDisplay = true
      setAccessibilityValue(isSelected ? NSLocalizedString("accent_color.selected", comment: "Selected") : nil)
    }
  }

  init(choice: AccentColorChoice, target: AnyObject, action: Selector) {
    self.choice = choice
    super.init(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
    self.target = target
    self.action = action
    translatesAutoresizingMaskIntoConstraints = false
    isBordered = false
    title = ""
    toolTip = choice.title
    setAccessibilityLabel(choice.title)
    widthAnchor.constraint(equalToConstant: 20).isActive = true
    heightAnchor.constraint(equalToConstant: 20).isActive = true
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func draw(_ dirtyRect: NSRect) {
    let dot = bounds.insetBy(dx: 2, dy: 2)
    if choice == .system {
      // A small colour wheel stands for "follow macOS".
      let colors: [NSColor] = [.systemBlue, .systemPurple, .systemPink, .systemRed,
                               .systemOrange, .systemYellow, .systemGreen]
      let center = NSPoint(x: dot.midX, y: dot.midY)
      let step = 360 / CGFloat(colors.count)
      for (i, color) in colors.enumerated() {
        let wedge = NSBezierPath()
        wedge.move(to: center)
        wedge.appendArc(withCenter: center, radius: dot.width / 2,
                        startAngle: 90 - CGFloat(i) * step, endAngle: 90 - CGFloat(i + 1) * step, clockwise: true)
        wedge.close()
        color.setFill()
        wedge.fill()
      }
    } else {
      choice.color.setFill()
      NSBezierPath(ovalIn: dot).fill()
    }
    // A hairline keeps light swatches (Neutral, Yellow) visible on light backgrounds.
    NSColor.black.withAlphaComponent(0.15).setStroke()
    let hairline = NSBezierPath(ovalIn: dot.insetBy(dx: 0.25, dy: 0.25))
    hairline.lineWidth = 0.5
    hairline.stroke()

    if isSelected {
      // macOS marks the chosen accent colour with a small dot in the middle of its swatch.
      let mark = NSRect(x: dot.midX - 3, y: dot.midY - 3, width: 6, height: 6)
      let markColor = choice == .system ? NSColor.white : choice.color.textColorOnFill
      (markColor == .black ? markColor.withAlphaComponent(0.7) : markColor).setFill()
      NSBezierPath(ovalIn: mark).fill()
    }
  }
}
