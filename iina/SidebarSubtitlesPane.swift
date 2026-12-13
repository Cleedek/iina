//
//  SidebarSubtitlesPane.swift
//  iina
//
//  Created by Hechen Li on 2026-06-15.
//  Copyright © 2026 lhc. All rights reserved.
//

fileprivate let ui = UIHelper.shared


class SidebarSubtitlesPane: SidebarScrollView {
  let prefObserver = Preference.Observer()
  weak var player: PlayerCore!

  init(player: PlayerCore) {
    self.player = player
    super.init(frame: .zero)
    verticalScroller?.controlSize = .mini

    drawsBackground = false

    // Cleedek: the subtitle track lists have a fixed number of visible rows (set with the steppers in
    // their headers) instead of upstream's draggable split view.
    let split = ui.vStack(spacing: .sidebarStackViewSpacing)

    // Cleedek: saved subtitle looks, above the track lists.
    let presetView = Container(SubPresetView()) {
      $0.padding(.all(.sidebarContainerPadding))
    }
    split.addArrangedSubview(presetView)
    presetView.widthAnchor.constraint(equalTo: split.widthAnchor).isActive = true

    let primaryTrackSelector = TrackSelector(
      .sub,
      player: player,
      observedKeys: [.iinaSIDChanged]
    )
    let primaryRowCount = TrackRowCountControl(
      preferenceKey: .primarySubTrackRowCount,
      trackSelector: primaryTrackSelector
    )
    let primaryHeader = ui.hStack(
      spacing: 8,
      ui.image("1.square.fill", size: 16, config: .sidebarIconConfig),
      ui.label("sidebar.primary", font: .boldSystemFont(ofSize: 12)),
      ui.flexibleSpace(),
      primaryRowCount,
      VisibilitySwitch(player: player, isPrimary: true),
    )
    primaryHeader.setHuggingPriority(.defaultHigh, for: .vertical)
    let primaryPane = ui.vStack(
      spacing: .sidebarItemSpacing,
      wantsToGrow: true,
      primaryHeader,
      Container(primaryTrackSelector) {
        $0.padding(.all)
      }
    )
    primaryPane.setHuggingPriority(.required, for: .vertical)
    split.addArrangedSubview(primaryPane)

    let secondaryTrackSelector = TrackSelector(
      .secondSub,
      player: player,
      observedKeys: [.iinaSIDChanged]
    )
    let secondaryRowCount = TrackRowCountControl(
      preferenceKey: .secondarySubTrackRowCount,
      trackSelector: secondaryTrackSelector
    )
    let secondaryHeader = ui.hStack(
      spacing: 8,
      ui.image("2.square.fill", size: 16, config: .sidebarIconConfig),
      ui.label("sidebar.secondary", font: .boldSystemFont(ofSize: 12)),
      ui.flexibleSpace(),
      secondaryRowCount,
      VisibilitySwitch(player: player, isPrimary: false),
    )
    secondaryHeader.setHuggingPriority(.defaultHigh, for: .vertical)
    let secondaryPane = ui.vStack(
      spacing: .sidebarItemSpacing,
      wantsToGrow: true,
      secondaryHeader,
      Container(secondaryTrackSelector) {
        $0.padding(.all)
      }
    )
    secondaryPane.setHuggingPriority(.required, for: .vertical)
    split.addArrangedSubview(secondaryPane)

    let stack = ui.vStack(spacing: .sidebarStackViewSpacing)
    stack.setHuggingPriority(.required, for: .vertical)
    split.addArrangedSubview(stack)

    stack.addArrangedSubview(Container(LoadSubtitleView(player: player)) {
      $0.padding(.all(.sidebarContainerPadding))
    })

    stack.addArrangedSubview(Container(SubPositionScaleDelayView(player: player)) {
      $0.padding(.all(.sidebarContainerPadding))
    })

    let textStyleView = Container(SubStyleView(player: player)) {
      $0.padding(.all(.sidebarContainerPadding))
    }
    stack.addArrangedSubview(textStyleView)

    let imageWarning = Container(ui.label(
      "sidebar.sub_settings_not_available", wrapping: true, isSmall: true, isSecondary: true)) {
        $0.padding(
          .vertical(.sidebarContainerPadding),
          .leading(.sidebarContainerPadding),
          .trailing(greaterThan: .sidebarContainerPadding)
        )
      }
    stack.addArrangedSubview(imageWarning)

    let assWarning = Container(ui.label(
      "sidebar.sub_style_warning", wrapping: true, isSmall: true, isSecondary: true)) {
        $0.padding(
          .vertical(.sidebarContainerPadding),
          .leading(.sidebarContainerPadding),
          .trailing(greaterThan: .sidebarContainerPadding)
        )
      }
    stack.addArrangedSubview(assWarning)

    documentView!.addSubview(split)
    split.padding(.horizontal(.sidebarMargin), from: self)
    split.padding(.top(4), .bottom(.sidebarMargin))

    let block = { (_: Notification) in
      let tracks = ([.sub, .secondSub] as [MPVTrack.TrackType]).compactMap {
        player.info.currentTrack($0)
      }
      let hasText = tracks.isEmpty || tracks.map { !$0.isImageSub }.reduce(false) { $0 || $1 }
      let isASS = tracks.map { $0.isAssSub }.reduce(false) { $0 || $1 }

      stack.setVisibilityPriority(hasText ? .mustHold : .notVisible, for: textStyleView)
      stack.setVisibilityPriority(hasText ? .notVisible : .mustHold, for: imageWarning)
      stack.setVisibilityPriority(isASS ? .mustHold : .notVisible, for: assWarning)
    }

    block(.init(name: .init("")))
    player.observe(.iinaSIDChanged, block: block)
    player.observe(.iinaTracklistChanged, block: block)
  }

  @MainActor required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}


fileprivate class TrackRowCountControl: NSView {
  private let preferenceKey: Preference.Key
  private weak var trackSelector: TrackSelector?
  private let countLabel = NSTextField(labelWithString: "")
  private let stepper = NSStepper()

  init(preferenceKey: Preference.Key, trackSelector: TrackSelector) {
    self.preferenceKey = preferenceKey
    self.trackSelector = trackSelector
    super.init(frame: .zero)

    translatesAutoresizingMaskIntoConstraints = false
    countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    countLabel.textColor = .secondaryLabelColor
    countLabel.alignment = .right
    countLabel.toolTip = NSLocalizedString("Visible subtitle rows", comment: "Number of visible subtitle track rows")
    countLabel.translatesAutoresizingMaskIntoConstraints = false

    stepper.controlSize = .mini
    stepper.minValue = 1
    stepper.maxValue = 10
    stepper.increment = 1
    stepper.target = self
    stepper.action = #selector(stepperAction(_:))
    stepper.toolTip = NSLocalizedString("Show fewer or more subtitle rows", comment: "Subtitle track row count control")
    stepper.translatesAutoresizingMaskIntoConstraints = false

    addSubview(countLabel)
    addSubview(stepper)
    NSLayoutConstraint.activate([
      countLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
      countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
      countLabel.widthAnchor.constraint(equalToConstant: 14),
      stepper.leadingAnchor.constraint(equalTo: countLabel.trailingAnchor, constant: 3),
      stepper.trailingAnchor.constraint(equalTo: trailingAnchor),
      stepper.topAnchor.constraint(equalTo: topAnchor),
      stepper.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])

    let savedCount = Preference.integer(for: preferenceKey).clamped(to: 1...10)
    stepper.integerValue = savedCount
    update(count: savedCount)
  }

  @objc private func stepperAction(_ sender: NSStepper) {
    let count = sender.integerValue
    Preference.set(count, for: preferenceKey)
    update(count: count)
  }

  private func update(count: Int) {
    countLabel.stringValue = "\(count)"
    trackSelector?.setVisibleTrackRows(count)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}


fileprivate class VisibilitySwitch: NSSwitch {
  private unowned let player: PlayerCore
  private let isPrimary: Bool

  init(player: PlayerCore, isPrimary: Bool) {
    self.player = player
    self.isPrimary = isPrimary
    super.init(frame: .zero)

    if #available(macOS 26, *) {
      controlSize = .mini
    }
    target = self
    action = #selector(switchAction)
    update()

    player.observe(.iinaSubVisibilityChanged) { [unowned self] _ in
      update()
    }
  }

  private func update() {
    let isVisible = isPrimary ?
      player.info.isSubVisible : player.info.isSecondSubVisible
    state = isVisible ? .on : .off
  }

  @objc private func switchAction(_ sender: AnyObject) {
    if isPrimary {
      player.toggleSubVisibility()
    } else {
      player.toggleSecondSubVisibility()
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}


fileprivate class LoadSubtitleView: NSView {
  private unowned let player: PlayerCore

  init(player: PlayerCore) {
    self.player = player
    super.init(frame: .zero)

    translatesAutoresizingMaskIntoConstraints = false

    let loadSubSegment = AccentSegmentedControl(
      labels: [NSLocalizedString("sidebar.load_subtitle", comment: ""), ""],
      trackingMode: .momentary,
      target: self,
      action: #selector(loadExternalSubAction)
    )
    loadSubSegment.trackingMode = .momentary
    loadSubSegment.target = self
    loadSubSegment.action = #selector(loadExternalSubAction)
    loadSubSegment.setImage(.sf("chevron.down"), forSegment: 1)

    let searchOnlineButton = ui.button(
      "sidebar.search_online", target: self, action: #selector(searchOnlineAction)
    )

    let stack = ui.hStack(
      spacing: 8,
      loadSubSegment,
      searchOnlineButton,
    )
    addSubview(stack)
    stack.padding(.all)
  }

  @objc func loadExternalSubAction(_ sender: NSSegmentedControl) {
    if sender.selectedSegment == 0 {
      let currentDir = player.info.currentURL?.deletingLastPathComponent()
      Utility.quickOpenPanel(title: "Load external subtitle", chooseDir: false, dir: currentDir,
                             sheetWindow: player.currentWindow,
                             allowedFileTypes: Utility.containsSubExt) { url in
        self.player.loadExternalSubFile(url, delay: true)
      }
    } else if sender.selectedSegment == 1 {
      player.mainWindow.showSubChooseMenu(forView: sender)
    }
  }

  @objc func searchOnlineAction(_ sender: AnyObject) {
    player.mainWindow.menuActionHandler.menuFindOnlineSub(.dummy)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}


fileprivate class SubDelayView: SidebarSliderView {
  var isPrimary: Bool = true

  override var titleImage: NSImage? {
    .sf("clock.arrow.trianglehead.counterclockwise.rotate.90", "clock.arrow.circlepath",
        withConfiguration: .sidebarIconConfig)
  }
  override var titleKey: String { "sidebar.delay" }
  override var tickMarkLabels: [String] {
    ["-5s", "0s", "+5s"]
  }
  override var notificationKey: Notification.Name {
    .iinaSubDelayChanged
  }

  override func setup() {
    slider.minValue = -5
    slider.maxValue = 5
    slider.numberOfTickMarks = 21
    if #available(macOS 26, *) {
      slider.neutralValue = 0
    }

    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    fmt.maximumSignificantDigits = 3
    input.formatter = fmt
  }

  override func indicatorLabel() -> String {
    "\(input.stringValue)s"
  }

  override func update() {
    let delayOption = isPrimary ? MPVOption.Subtitles.subDelay : MPVOption.Subtitles.secondarySubDelay
    let subDelay = player.mpv.getDouble(delayOption)
    slider.doubleValue = subDelay
    input.doubleValue = subDelay
    resetButton.isHidden = slider.doubleValue == 0
    updateIndicator()
  }

  override func sliderAction() {
    let eventType = NSApp.currentEvent!.type
    if eventType == .leftMouseDown {
      slider.allowsTickMarkValuesOnly = true
    }
    if eventType == .leftMouseUp {
      slider.allowsTickMarkValuesOnly = false
    }
    let sliderValue = slider.doubleValue
    input.doubleValue = sliderValue
    updateIndicator()
    if let event = NSApp.currentEvent {
      if event.type == .leftMouseUp {
        player.setSubDelay(sliderValue, forPrimary: isPrimary)
      }
    }
  }

  override func customEditFinishedAction() {
    if input.stringValue.isEmpty {
      input.stringValue = "0"
    }
    let value = input.doubleValue
    player.setSubDelay(value, forPrimary: isPrimary)
    slider.doubleValue = value
    if let window = input.window {
      window.makeFirstResponder(window.contentView)
    }
  }

  override func resetButtonAction() {
    player.setSubDelay(0, forPrimary: isPrimary)
  }
}


fileprivate class SubPositionScaleDelayView: NSView {
  private unowned let player: PlayerCore
  var isPrimary: Bool = true

  private var primarySwitch: NSSegmentedControl!
  private var positionSlider: NSSlider!
  private var delayView: SubDelayView!
  private var scaleSlider: NSSlider!

  init(player: PlayerCore) {
    self.player = player
    super.init(frame: .zero)

    translatesAutoresizingMaskIntoConstraints = false

    self.primarySwitch = AccentSegmentedControl()
    primarySwitch.controlSize = .small
    primarySwitch.segmentCount = 2
    primarySwitch.setLabel(NSLocalizedString("sidebar.primary", comment: ""), forSegment: 0)
    primarySwitch.setLabel(NSLocalizedString("sidebar.secondary", comment: ""), forSegment: 1)
    primarySwitch.selectedSegment = 0
    primarySwitch.setContentHuggingPriority(.init(100), for: .horizontal)
    primarySwitch.segmentDistribution = .fillEqually
    primarySwitch.target = self
    primarySwitch.action = #selector(switchAction)

    self.positionSlider = NSSlider()
    positionSlider.minValue = 0
    positionSlider.maxValue = 100
    positionSlider.controlSize = .small
    positionSlider.target = self
    positionSlider.action = #selector(positionAction)

    if #available(macOS 26.0, *) {
      positionSlider.tintProminence = .none
    }

    self.scaleSlider = NSSlider()
    scaleSlider.minValue = -5
    scaleSlider.maxValue = 5
    scaleSlider.controlSize = .small
    scaleSlider.target = self
    scaleSlider.action = #selector(scaleAction)
    if #available(macOS 26.0, *) {
      scaleSlider.neutralValue = 0
    }

    let scaleResetButton = NSButton(
      image: .sf("arrow.counterclockwise.circle.fill")!,
      target: self, action: #selector(scaleResetButtonAction)
    )
    scaleResetButton.bezelStyle = .smallSquare
    scaleResetButton.isBordered = false

    self.delayView = SubDelayView(player: player)

    // Cleedek: swap where the primary and secondary subtitles are drawn.
    let swapButton = NSButton(
      image: NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: nil)!,
      target: self, action: #selector(swapAction)
    )
    swapButton.bezelStyle = .smallSquare
    swapButton.isBordered = false
    swapButton.toolTip = Constants.String.swapSubPositions

    let stack = ui.vStack(
      spacing: .sidebarItemSpacing,
      wantsToGrow: true,
      primarySwitch,
      ui.space(),
      delayView,
      ui.hStack(
        spacing: 8,
        ui.image("arrow.up.and.down", size: 16, config: .sidebarIconConfig),
        ui.label("sidebar.position", font: .boldSystemFont(ofSize: 12)),
        ui.flexibleSpace(),
        swapButton,
      ),
      positionSlider,
      ui.hStack(
        spacing: 8,
        ui.image("plus.magnifyingglass", size: 16, config: .sidebarIconConfig),
        ui.label("sidebar.scale", font: .boldSystemFont(ofSize: 12)),
        ui.flexibleSpace(),
      ),
      ui.hStack(
        spacing: 8,
        scaleSlider,
        scaleResetButton,
      ),
    )
    addSubview(stack)
    stack.padding(.all)

    update()
    player.observe(.iinaSubPositionChanged) { [unowned self] _ in
      updatePosition()
    }
    player.observe(.iinaSubScaleChanged) { [unowned self] _ in
      updateScale()
    }
  }

  private func update() {
    updatePosition()
    updateScale()
    delayView.update()
  }

  private func updatePosition() {
    let posOption = isPrimary ? MPVOption.Subtitles.subPos : MPVOption.Subtitles.secondarySubPos
    positionSlider.intValue = Int32(player.mpv.getInt(posOption))
  }

  private func updateScale() {
    let scaleOption = isPrimary ? MPVOption.Subtitles.subScale : MPVOption.Subtitles.secondarySubScale
    let currSubScale = player.mpv.getDouble(scaleOption).clamped(to: 0.1...10)
    let displaySubScale = Utility.toDisplaySubScale(fromRealSubScale: currSubScale)
    scaleSlider.doubleValue = displaySubScale + (displaySubScale > 0 ? -1 : 1)
  }

  @objc private func switchAction(_ sender: AnyObject) {
    isPrimary = primarySwitch.selectedSegment == 0
    delayView.isPrimary = isPrimary
    update()
  }

  @objc private func swapAction(_ sender: AnyObject) {
    player.swapSubPositions()
  }

  @objc private func positionAction(_ sender: AnyObject) {
    player.setSubPos(Int(positionSlider.intValue), forPrimary: isPrimary)
  }

  @objc private func scaleAction(_ sender: AnyObject) {
    let value = scaleSlider.doubleValue
    let mappedValue: Double, realValue: Double
    // map [-10, -1], [1, 10] to [-9, 9], bounds may change in future
    if value > 0 {
      mappedValue = round((value + 1) * 20) / 20
      realValue = mappedValue
    } else {
      mappedValue = round((value - 1) * 20) / 20
      realValue = 1 / mappedValue
    }
    player.setSubScale(realValue, forPrimary: isPrimary)
  }

  @objc private func scaleResetButtonAction(_ sender: AnyObject) {
    player.setSubScale(1, forPrimary: isPrimary)
    scaleSlider.doubleValue = 0
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}


fileprivate class SubStyleView: NSView {
  private unowned let player: PlayerCore

  private var fontChooser: NSButton!
  private var fontSizePicker: NSPopUpButton!
  private var borderSizePicker: NSPopUpButton!
  private var textColorWell: NSColorWell!
  private var backgroundColorWell: NSColorWell!
  private var borderColorWell: NSColorWell!

  init(player: PlayerCore) {
    self.player = player
    super.init(frame: .zero)

    translatesAutoresizingMaskIntoConstraints = false

    self.fontChooser = NSButton()
    fontChooser.bezelStyle = .push
    fontChooser.widthAnchor.constraint(lessThanOrEqualToConstant: 200).isActive = true
    fontChooser.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    fontChooser.target = self
    fontChooser.action = #selector(chooseSubFontAction)

    self.fontSizePicker = NSPopUpButton()
    for i in stride(from: 25, through: 75, by: 5) {
      fontSizePicker.addItem(withTitle: "\(i)")
    }
    fontSizePicker.size(width: 60)
    fontSizePicker.target = self
    fontSizePicker.action = #selector(chooseSubFontSizeAction)

    self.borderSizePicker = NSPopUpButton()
    borderSizePicker.addItems(withTitles: [
      "0", "0.25", "0.5", "1", "1.5", "2", "2.5", "3", "4", "5"
    ])
    borderSizePicker.size(width: 60)
    borderSizePicker.target = self
    borderSizePicker.action = #selector(chooseSubBorderSizeAction)

    let fontStackLabel = ui.label("sidebar.font", font: .boldSystemFont(ofSize: 12))
    fontStackLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    let fontStack = ui.hStack(
      spacing: 8,
      ui.image("textformat", size: 16, config: .sidebarIconConfig),
      fontStackLabel,
      ui.flexibleSpace(),
      fontChooser,
      fontSizePicker,
    )

    let stack = ui.vStack(
      spacing: .sidebarItemSpacing,
      fontStack,
      ui.hStack(
        spacing: 8,
        ui.image("paintpalette.fill", size: 16, config: .sidebarIconConfig),
        ui.label("sidebar.color", font: .boldSystemFont(ofSize: 12)),
        ui.flexibleSpace(),
        createColorWell(\.textColorWell, tag: 1),
      ),
      ui.hStack(
        spacing: 8,
        ui.image("inset.filled.circle.dashed", "circle.dashed.inset.filled", "circle.dashed.inset.fill", size: 16, config: .sidebarIconConfig),
        ui.label("sidebar.border", font: .boldSystemFont(ofSize: 12)),
        ui.flexibleSpace(),
        borderSizePicker,
        createColorWell(\.borderColorWell, tag: 3),
        createClearColorButton(tag: 3),
      ),
      ui.hStack(
        spacing: 8,
        ui.image("shadow", size: 16, config: .sidebarIconConfig),
        ui.label("sidebar.shadow", font: .boldSystemFont(ofSize: 12)),
        ui.flexibleSpace(),
        createColorWell(\.backgroundColorWell, tag: 2),
        createClearColorButton(tag: 2),
      )
    )

    addSubview(stack)
    stack.padding(.all)

    update()
    updateTextStyle()
    player.observe(.iinaSubFontChanged) { [unowned self] _ in
      update()
    }
    // Cleedek: a subtitle preset changes the font, size and colours all at once.
    presetObserver = NotificationCenter.default.addObserver(
      forName: .iinaSubtitlePresetsChanged, object: nil, queue: .main) { [weak self] _ in
      self?.update()
      self?.updateTextStyle()
    }
  }

  private var presetObserver: NSObjectProtocol?

  deinit {
    if let presetObserver { NotificationCenter.default.removeObserver(presetObserver) }
  }

  private func createColorWell(_ keyPath: ReferenceWritableKeyPath<SubStyleView, NSColorWell?>, tag: Int) -> NSColorWell {
    let colorWell = if #available(macOS 13.0, *) {
      NSColorWell()
    } else {
      RoundedColorWell()
    }
    colorWell.tag = tag
    colorWell.translatesAutoresizingMaskIntoConstraints = false
    if #available(macOS 13.0, *) {
      colorWell.colorWellStyle = .expanded
    } else {
      colorWell.size(width: 24)
    }
    colorWell.size(height: 24)
    colorWell.target = self
    colorWell.action = #selector(colorAction)
    self[keyPath: keyPath] = colorWell
    return colorWell
  }

  private func createClearColorButton(tag: Int) -> NSButton {
    let button = NSButton(
      image: .sf("xmark.circle.fill")!,
      target: self,
      action: #selector(clearColorAction(_:))
    )
    button.tag = tag
    button.bezelStyle = .smallSquare
    button.isBordered = false
    button.toolTip = NSLocalizedString("Clear Color", comment: "")
    return button
  }

  /// Cleedek: make the background (shadow) or border color fully transparent.
  @objc private func clearColorAction(_ sender: NSButton) {
    let color = NSColor.clear.usingColorSpace(.deviceRGB)!.mpvColorString
    switch sender.tag {
    case 2:
      backgroundColorWell.color = .clear
      player.setSubTextBgColor(color)
    case 3:
      borderColorWell.color = .clear
      player.setSubTextBorderColor(color)
    default:
      break
    }
  }

  private func update() {
    let subFont = player.mpv.getString(MPVOption.Subtitles.subFont) ??
      NSLocalizedString("sidebar.font", comment: "");
    fontChooser.title = subFont
  }

  private func updateTextStyle() {
    let fontSize = player.mpv.getInt(MPVOption.Subtitles.subFontSize)
    fontSizePicker.selectItem(withTitle: fontSize.description)

    let borderWidth = player.mpv.getDouble(MPVOption.Subtitles.subOutlineSize)
    borderSizePicker.selectItem(at: -1)
    borderSizePicker.itemArray.forEach { item in
      if borderWidth == Double(item.title) {
        borderSizePicker.select(item)
      }
    }

    for (op, colorWell) in [
      (MPVOption.Subtitles.subColor, textColorWell),
      (MPVOption.Subtitles.subOutlineColor, borderColorWell),
      (MPVOption.Subtitles.subBackColor, backgroundColorWell),
    ] {
      if let colorString = player.mpv.getString(op), let color = NSColor(mpvColorString: colorString) {
        colorWell?.color = color
      }
    }
  }

  @objc func chooseSubFontAction(_ sender: AnyObject) {
    player.chooseSubFont()
  }

  @objc func chooseSubFontSizeAction(_ sender: AnyObject) {
    guard let title = fontSizePicker.selectedItem?.title, let value = Double(title) else { return }
    player.setSubTextSize(value)
  }

  @objc func chooseSubBorderSizeAction(_ sender: AnyObject) {
    guard let title = borderSizePicker.selectedItem?.title, let value = Double(title) else { return }
    player.setSubTextBorderSize(value)
  }

  @objc func colorAction(_ sender: NSColorWell) {
    let color = sender.color.mpvColorString
    switch sender.tag {
    case 1: player.setSubTextColor(color)
    case 2: player.setSubTextBgColor(color)
    case 3: player.setSubTextBorderColor(color)
    default: break
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}

// MARK: - Subtitle presets (Cleedek)

/// Named snapshots of the subtitle look: font, size, colours, outline, shadow and where each track
/// is drawn. Applying a preset writes its values back to the settings, and the settings observers
/// in `MPVController` pass them on to every open player.
enum SubtitlePresets {
  /// The settings a preset saves. Track choice and delay belong to the video, so they are left out.
  static let keys: [Preference.Key] = [
    .subTextFont, .subTextSize, .subTextColorString, .subBold, .subItalic, .subBlur, .subSpacing,
    .subBorderSize, .subBorderColorString, .subShadowSize, .subShadowColorString, .subBorderStyle,
    .subAlignX, .subAlignY, .subMarginX, .subMarginY, .subPos, .secondarySubPos, .subScale,
    .subKeepSinglePosition, .subOverrideLevel, .secondarySubOverrideLevel,
  ]

  /// Whether each subtitle track is shown. These are not settings but the state of the player, so
  /// they are stored in the preset under their own names. A preset saved before they existed leaves
  /// visibility alone.
  static let showPrimaryKey = "showPrimarySub"
  static let showSecondaryKey = "showSecondarySub"

  struct Preset {
    var id: String
    var name: String
    var values: [String: Any]

    var dictionary: [String: Any] { ["id": id, "name": name, "values": values] }

    init(id: String = UUID().uuidString, name: String, values: [String: Any]) {
      self.id = id
      self.name = name
      self.values = values
    }

    init?(_ dictionary: Any) {
      guard let dictionary = dictionary as? [String: Any],
            let id = dictionary["id"] as? String,
            let name = dictionary["name"] as? String,
            let values = dictionary["values"] as? [String: Any] else { return nil }
      self.init(id: id, name: name, values: values)
    }
  }

  /// The saved presets. The first time this is read, today's settings become the first preset, so
  /// the setup someone already uses is never lost.
  static var all: [Preset] {
    get {
      let stored = (Preference.array(for: .subtitlePresets) ?? []).compactMap(Preset.init)
      if !stored.isEmpty { return stored }
      let first = Preset(name: NSLocalizedString("sidebar.sub_preset.first_name", comment: "Dual Subtitles"),
                         values: currentValues())
      Preference.set([first.dictionary], for: .subtitlePresets)
      Preference.set(first.id, for: .currentSubtitlePreset)
      return [first]
    }
    set {
      Preference.set(newValue.map(\.dictionary), for: .subtitlePresets)
      NotificationCenter.default.post(name: .iinaSubtitlePresetsChanged, object: nil)
    }
  }

  static var currentID: String? {
    let id = Preference.string(for: .currentSubtitlePreset)
    return id?.isEmpty == false ? id : nil
  }

  static func currentValues() -> [String: Any] {
    var values: [String: Any] = [:]
    for key in keys {
      values[key.rawValue] = Preference.value(for: key)
    }
    let info = PlayerCore.active.info
    values[showPrimaryKey] = info.isSubVisible
    values[showSecondaryKey] = info.isSecondSubVisible
    return values
  }

  static var current: Preset? {
    guard let id = currentID else { return nil }
    return all.first { $0.id == id }
  }

  /// Which tracks the current preset shows, for a video that is just starting. `nil` when the preset
  /// doesn't say.
  static var currentVisibility: (primary: Bool?, secondary: Bool?) {
    let values = current?.values
    return (values?[showPrimaryKey] as? Bool, values?[showSecondaryKey] as? Bool)
  }

  /// Whether the settings now differ from what `preset` saved.
  static func isModified(_ preset: Preset) -> Bool {
    let current = currentValues()
    return (keys.map(\.rawValue) + [showPrimaryKey, showSecondaryKey]).contains { key in
      !sameValue(current[key], preset.values[key])
    }
  }

  private static func sameValue(_ a: Any?, _ b: Any?) -> Bool {
    // A preset saved before a key existed keeps today's value for it.
    guard let b else { return true }
    guard let a else { return false }
    if let a = a as? NSNumber, let b = b as? NSNumber {
      return abs(a.doubleValue - b.doubleValue) < 0.0001
    }
    return (a as? NSObject)?.isEqual(b) ?? false
  }

  static func apply(_ preset: Preset) {
    for key in keys {
      if let value = preset.values[key.rawValue] {
        Preference.set(value, for: key)
      }
    }
    let primary = preset.values[showPrimaryKey] as? Bool
    let secondary = preset.values[showSecondaryKey] as? Bool
    for player in PlayerCore.playerCores where player.info.state.active {
      if let primary { player.toggleSubVisibility(primary) }
      if let secondary { player.toggleSecondSubVisibility(secondary) }
    }
    Preference.set(preset.id, for: .currentSubtitlePreset)
    NotificationCenter.default.post(name: .iinaSubtitlePresetsChanged, object: nil)
  }

  @discardableResult
  static func saveCurrent(named name: String) -> Preset {
    let preset = Preset(name: name, values: currentValues())
    all.append(preset)
    Preference.set(preset.id, for: .currentSubtitlePreset)
    NotificationCenter.default.post(name: .iinaSubtitlePresetsChanged, object: nil)
    return preset
  }

  static func updateWithCurrent(_ id: String) {
    all = all.map { $0.id == id ? Preset(id: $0.id, name: $0.name, values: currentValues()) : $0 }
  }

  static func rename(_ id: String, to name: String) {
    all = all.map { $0.id == id ? Preset(id: $0.id, name: name, values: $0.values) : $0 }
  }

  static func delete(_ id: String) {
    if currentID == id {
      Preference.set("", for: .currentSubtitlePreset)
    }
    all = all.filter { $0.id != id }
  }
}

/// The preset list at the top of the Subtitles tab: tap a preset to apply it, save the current look
/// as a new one, and update or revert a preset after changing the style below.
fileprivate class SubPresetView: NSView {
  private let rowsStack: NSStackView
  private let changedRow: NSStackView
  private var observers: [NSObjectProtocol] = []
  private var refreshScheduled = false

  init() {
    rowsStack = ui.vStack(spacing: 2)
    changedRow = ui.hStack(spacing: 6)
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let addButton = NSButton(image: .sf("plus")!, target: self, action: #selector(saveAsAction))
    addButton.bezelStyle = .smallSquare
    addButton.isBordered = false
    addButton.toolTip = NSLocalizedString("sidebar.sub_preset.save_as", comment: "")
    addButton.setAccessibilityLabel(addButton.toolTip)

    let header = ui.hStack(
      spacing: 8,
      ui.image("square.stack.3d.up.fill", size: 16, config: .sidebarIconConfig),
      ui.label("sidebar.sub_presets", font: .boldSystemFont(ofSize: 12)),
      ui.flexibleSpace(),
      addButton,
    )

    let changedLabel = ui.label("sidebar.sub_preset.changed", isSmall: true, isSecondary: true)
    let updateButton = NSButton(title: NSLocalizedString("sidebar.sub_preset.update", comment: ""),
                                target: self, action: #selector(updateAction))
    let revertButton = NSButton(title: NSLocalizedString("sidebar.sub_preset.revert", comment: ""),
                                target: self, action: #selector(revertAction))
    for button in [updateButton, revertButton] {
      button.controlSize = .small
      button.bezelStyle = .push
    }
    changedRow.setViews([changedLabel, ui.flexibleSpace(4), revertButton, updateButton], in: .leading)

    let stack = ui.vStack(spacing: .sidebarItemSpacing, header, rowsStack, changedRow)
    addSubview(stack)
    stack.padding(.all)
    rowsStack.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    changedRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

    let center = NotificationCenter.default
    for name in [Notification.Name.iinaSubtitlePresetsChanged, .iinaAccentColorChanged,
                 .iinaSubVisibilityChanged, UserDefaults.didChangeNotification] {
      observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        self?.scheduleRefresh()
      })
    }
    refresh()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  /// Settings change many times in a row while a preset is applied; redraw once afterwards.
  private func scheduleRefresh() {
    guard !refreshScheduled else { return }
    refreshScheduled = true
    DispatchQueue.main.async { [weak self] in
      self?.refreshScheduled = false
      self?.refresh()
    }
  }

  /// What the rows currently show, so unrelated settings changes don't rebuild them.
  private var shownRows = ""

  private func refresh() {
    let presets = SubtitlePresets.all
    let currentID = SubtitlePresets.currentID
    let signature = presets.map { $0.id + $0.name }.joined(separator: "|") + "#" + (currentID ?? "") +
      "#" + AccentColorChoice.current.rawValue
    if signature != shownRows {
      shownRows = signature
      let rows = presets.map { preset in
        SubPresetRow(preset: preset, isCurrent: preset.id == currentID, owner: self)
      }
      rowsStack.setViews(rows, in: .top)
      rows.forEach { $0.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true }
    }

    let current = presets.first { $0.id == currentID }
    changedRow.isHidden = !(current.map(SubtitlePresets.isModified) ?? false)
  }

  // MARK: Actions

  func apply(_ preset: SubtitlePresets.Preset) {
    SubtitlePresets.apply(preset)
  }

  @objc private func saveAsAction() {
    let suggested = String(format: NSLocalizedString("sidebar.sub_preset.new_name", comment: "Preset %d"),
                           SubtitlePresets.all.count + 1)
    askForName(title: NSLocalizedString("sidebar.sub_preset.save_as", comment: ""), initial: suggested) { name in
      SubtitlePresets.saveCurrent(named: name)
    }
  }

  @objc private func updateAction() {
    guard let id = SubtitlePresets.currentID else { return }
    SubtitlePresets.updateWithCurrent(id)
  }

  @objc private func revertAction() {
    guard let id = SubtitlePresets.currentID,
          let preset = SubtitlePresets.all.first(where: { $0.id == id }) else { return }
    SubtitlePresets.apply(preset)
  }

  func rename(_ preset: SubtitlePresets.Preset) {
    askForName(title: NSLocalizedString("sidebar.sub_preset.rename", comment: ""), initial: preset.name) { name in
      SubtitlePresets.rename(preset.id, to: name)
    }
  }

  func updateWithCurrent(_ preset: SubtitlePresets.Preset) {
    SubtitlePresets.updateWithCurrent(preset.id)
  }

  func delete(_ preset: SubtitlePresets.Preset) {
    let alert = NSAlert()
    alert.messageText = String(format: NSLocalizedString("sidebar.sub_preset.delete_confirm", comment: ""), preset.name)
    alert.addButton(withTitle: NSLocalizedString("sidebar.sub_preset.delete", comment: ""))
    alert.addButton(withTitle: NSLocalizedString("general.cancel", comment: "Cancel"))
    alert.buttons.first?.hasDestructiveAction = true
    present(alert) { response in
      guard response == .alertFirstButtonReturn else { return }
      SubtitlePresets.delete(preset.id)
    }
  }

  private func askForName(title: String, initial: String, completion: @escaping (String) -> Void) {
    let alert = NSAlert()
    alert.messageText = title
    let field = NSTextField(string: initial)
    field.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
    alert.accessoryView = field
    alert.addButton(withTitle: NSLocalizedString("general.ok", comment: "OK"))
    alert.addButton(withTitle: NSLocalizedString("general.cancel", comment: "Cancel"))
    alert.window.initialFirstResponder = field
    present(alert) { response in
      let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      guard response == .alertFirstButtonReturn, !name.isEmpty else { return }
      completion(name)
    }
  }

  private func present(_ alert: NSAlert, completion: @escaping (NSApplication.ModalResponse) -> Void) {
    if let window {
      alert.beginSheetModal(for: window, completionHandler: completion)
    } else {
      completion(alert.runModal())
    }
  }
}

/// One preset in the list. Click applies it; the "…" button and right-click offer rename, update
/// and delete.
fileprivate class SubPresetRow: NSView {
  private let preset: SubtitlePresets.Preset
  private let isCurrent: Bool
  private weak var owner: SubPresetView?
  private var hoverTrackingArea: NSTrackingArea?
  private var isHovering = false {
    didSet { needsDisplay = true }
  }

  init(preset: SubtitlePresets.Preset, isCurrent: Bool, owner: SubPresetView) {
    self.preset = preset
    self.isCurrent = isCurrent
    self.owner = owner
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let name = NSTextField(labelWithString: preset.name)
    name.font = .systemFont(ofSize: 13, weight: isCurrent ? .semibold : .regular)
    name.lineBreakMode = .byTruncatingTail
    name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    let check = NSImageView(image: .sf("checkmark")!)
    check.symbolConfiguration = .init(pointSize: 11, weight: .bold)
    check.contentTintColor = UIHelper.accentSelectionColor
    check.isHidden = !isCurrent

    let more = NSButton(image: .sf("ellipsis")!, target: self, action: #selector(showMenu(_:)))
    more.bezelStyle = .smallSquare
    more.isBordered = false
    more.toolTip = NSLocalizedString("sidebar.sub_preset.more", comment: "")
    more.setAccessibilityLabel(more.toolTip)

    let stack = ui.hStack(spacing: 8, check, name, ui.flexibleSpace(), more)
    addSubview(stack)
    stack.padding(.vertical(5), .leading(8), .trailing(6))
    check.size(width: 12)
    menu = makeMenu()

    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(preset.name)
    setAccessibilitySelected(isCurrent)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func draw(_ dirtyRect: NSRect) {
    guard isCurrent || isHovering else { return }
    let alpha: CGFloat = isCurrent ? 0.18 : 0.08
    (isCurrent ? UIHelper.accentSelectionColor : NSColor.labelColor).withAlphaComponent(alpha).setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
    let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    hoverTrackingArea = area
  }

  override func mouseEntered(with event: NSEvent) { isHovering = true }
  override func mouseExited(with event: NSEvent) { isHovering = false }

  override func mouseUp(with event: NSEvent) {
    guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    owner?.apply(preset)
  }

  override func accessibilityPerformPress() -> Bool {
    owner?.apply(preset)
    return true
  }

  private func makeMenu() -> NSMenu {
    let menu = NSMenu()
    menu.addItem(withTitle: NSLocalizedString("sidebar.sub_preset.rename", comment: ""),
                 action: #selector(renameAction), keyEquivalent: "").target = self
    menu.addItem(withTitle: NSLocalizedString("sidebar.sub_preset.update_with_current", comment: ""),
                 action: #selector(updateAction), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: NSLocalizedString("sidebar.sub_preset.delete", comment: ""),
                 action: #selector(deleteAction), keyEquivalent: "").target = self
    return menu
  }

  @objc private func showMenu(_ sender: NSButton) {
    menu?.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
  }

  @objc private func renameAction() { owner?.rename(preset) }
  @objc private func updateAction() { owner?.updateWithCurrent(preset) }
  @objc private func deleteAction() { owner?.delete(preset) }
}
