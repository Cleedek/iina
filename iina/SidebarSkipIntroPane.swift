//
//  SidebarSkipIntroPane.swift
//  iina
//

import Cocoa

private let skipIntroUI = UIHelper.shared

final class SidebarSkipIntroPane: SidebarScrollView, NSTextFieldDelegate {
  private weak var player: PlayerCore!
  private let automaticSwitch = NSSwitch()
  private let startOffsetField = NSTextField()
  private let startOffsetStepper = NSStepper()
  private let endOffsetField = NSTextField()
  private let endOffsetStepper = NSStepper()
  private let identifyButton = NSButton(title: NSLocalizedString("skip_intro.identify", comment: "Identify Episode"),
                                        target: nil,
                                        action: nil)
  private let useCustomSwitch = NSSwitch()
  private let seriesField = NSTextField()
  private let startField = NSTextField()
  private let endField = NSTextField()
  private lazy var startNowButton = makeCurrentTimeButton(action: #selector(useCurrentTimeForStart))
  private lazy var endNowButton = makeCurrentTimeButton(action: #selector(useCurrentTimeForEnd))
  private let statusLabel = NSTextField(wrappingLabelWithString: "")
  private let clearButton = NSButton(title: NSLocalizedString("skip_intro.custom.clear", comment: "Clear custom intro"),
                                     target: nil,
                                     action: nil)
  private let saveButton = NSButton(title: NSLocalizedString("skip_intro.custom.save", comment: "Save custom intro"),
                                    target: nil,
                                    action: nil)

  init(player: PlayerCore) {
    self.player = player
    super.init(frame: .zero)
    drawsBackground = false

    automaticSwitch.controlSize = .small
    automaticSwitch.state = Preference.bool(for: .autoSkipIntro) ? .on : .off
    automaticSwitch.target = self
    automaticSwitch.action = #selector(automaticChanged)
    configureOffsetControls(startOffsetField, stepper: startOffsetStepper,
                            value: Double(Preference.float(for: .skipIntroStartOffset)))
    configureOffsetControls(endOffsetField, stepper: endOffsetStepper,
                            value: Double(Preference.float(for: .skipIntroEndOffset)))
    identifyButton.target = self
    identifyButton.action = #selector(identifyEpisode)
    identifyButton.bezelStyle = .rounded
    identifyButton.controlSize = .small
    useCustomSwitch.controlSize = .small
    useCustomSwitch.target = self
    useCustomSwitch.action = #selector(useCustomChanged)

    let behavior = skipIntroUI.vStack(
      spacing: 6,
      skipIntroUI.hStack(
        skipIntroUI.image("forward.end.fill", size: 18),
        skipIntroUI.label("skip_intro.settings.automatic", font: .systemFont(ofSize: 13, weight: .semibold)),
        skipIntroUI.flexibleSpace(),
        automaticSwitch
      ),
      skipIntroUI.label("skip_intro.settings.automatic_help", wrapping: true, isSmall: true, isSecondary: true),
      offsetRow("skip_intro.settings.start_offset", field: startOffsetField, stepper: startOffsetStepper),
      offsetRow("skip_intro.settings.end_offset", field: endOffsetField, stepper: endOffsetStepper),
      skipIntroUI.label("skip_intro.settings.offsets_help", wrapping: true, isSmall: true, isSecondary: true),
      skipIntroUI.hStack(skipIntroUI.flexibleSpace(), identifyButton)
    )

    configureInput(seriesField, placeholder: NSLocalizedString("skip_intro.custom.series_placeholder", comment: "Series name"))
    configureInput(startField, placeholder: "00:00", monospaced: true)
    configureInput(endField, placeholder: "01:30", monospaced: true)

    clearButton.target = self
    clearButton.action = #selector(clearCustomIntro)
    clearButton.bezelStyle = .rounded
    clearButton.controlSize = .small
    saveButton.target = self
    saveButton.action = #selector(saveCustomIntro)
    saveButton.bezelStyle = .rounded
    saveButton.controlSize = .small

    statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    statusLabel.textColor = .secondaryLabelColor
    statusLabel.isHidden = true

    let custom = skipIntroUI.vStack(
      spacing: 10,
      skipIntroUI.hStack(
        skipIntroUI.image("slider.horizontal.2.square", size: 18),
        skipIntroUI.label("skip_intro.custom.title", font: .systemFont(ofSize: 13, weight: .semibold)),
        skipIntroUI.flexibleSpace(),
        skipIntroUI.label("skip_intro.custom.use", isSmall: true),
        useCustomSwitch
      ),
      skipIntroUI.label("skip_intro.custom.help", wrapping: true, isSmall: true, isSecondary: true),
      labeledRow("skip_intro.custom.series", field: seriesField),
      timeRow("skip_intro.custom.start", field: startField, currentButton: startNowButton),
      timeRow("skip_intro.custom.end", field: endField, currentButton: endNowButton),
      statusLabel,
      skipIntroUI.hStack(skipIntroUI.flexibleSpace(), clearButton, saveButton)
    )

    let stack = skipIntroUI.vStack(spacing: .sidebarStackViewSpacing)
    stack.addArrangedSubview(Container(behavior) { $0.padding(.all(.sidebarContainerPadding)) })
    stack.addArrangedSubview(Container(custom) { $0.padding(.all(.sidebarContainerPadding)) })
    documentView!.addSubview(stack)
    stack.padding(.horizontal(.sidebarMargin), .vertical(4))

    player.observe(.iinaFileLoaded) { [weak self] _ in self?.refresh() }
    refresh()
  }

  @MainActor required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private func configureInput(_ field: NSTextField, placeholder: String, monospaced: Bool = false) {
    field.translatesAutoresizingMaskIntoConstraints = false
    field.placeholderString = placeholder
    field.controlSize = .small
    field.font = monospaced ? .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular) :
      .systemFont(ofSize: NSFont.smallSystemFontSize)
    field.delegate = self
    field.heightAnchor.constraint(equalToConstant: 24).isActive = true
  }

  private func configureOffsetControls(_ field: NSTextField, stepper: NSStepper, value: Double) {
    let formatter = NumberFormatter()
    formatter.minimum = -10
    formatter.maximum = 10
    formatter.minimumFractionDigits = 0
    formatter.maximumFractionDigits = 1
    formatter.allowsFloats = true

    field.controlSize = .small
    field.translatesAutoresizingMaskIntoConstraints = false
    field.alignment = .right
    field.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
    field.formatter = formatter
    field.target = self
    field.action = #selector(offsetChanged)
    field.cell?.sendsActionOnEndEditing = true
    field.widthAnchor.constraint(equalToConstant: 48).isActive = true

    stepper.controlSize = .small
    stepper.translatesAutoresizingMaskIntoConstraints = false
    stepper.minValue = -10
    stepper.maxValue = 10
    stepper.increment = 0.5
    stepper.valueWraps = false
    stepper.target = self
    stepper.action = #selector(offsetChanged)
    updateOffsetControls(field, stepper: stepper, value: value)
  }

  private func offsetRow(_ key: String, field: NSTextField, stepper: NSStepper) -> NSStackView {
    skipIntroUI.hStack(
      skipIntroUI.label(key, isSmall: true),
      skipIntroUI.flexibleSpace(),
      field,
      skipIntroUI.label("skip_intro.settings.seconds", isSmall: true, isSecondary: true),
      stepper
    )
  }

  private func labeledRow(_ key: String, field: NSTextField) -> NSStackView {
    let label = skipIntroUI.label(key, isSmall: true)
    label.widthAnchor.constraint(equalToConstant: 48).isActive = true
    return skipIntroUI.hStack(label, field)
  }

  private func timeRow(_ key: String, field: NSTextField, currentButton: NSButton) -> NSStackView {
    let label = skipIntroUI.label(key, isSmall: true)
    label.widthAnchor.constraint(equalToConstant: 48).isActive = true
    field.widthAnchor.constraint(equalToConstant: 76).isActive = true
    return skipIntroUI.hStack(label, field, currentButton, skipIntroUI.flexibleSpace())
  }

  private func makeCurrentTimeButton(action: Selector) -> NSButton {
    let button = NSButton(title: NSLocalizedString("skip_intro.custom.use_current", comment: "Use current playback time"),
                          target: self,
                          action: action)
    button.isBordered = false
    button.controlSize = .small
    button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    return button
  }

  private func refresh() {
    let url = player.info.currentURL
    seriesField.stringValue = IntroCustomTimingStore.suggestedSeriesTitle(for: url)
    if let timing = IntroCustomTimingStore.storedTiming(for: url) {
      seriesField.stringValue = timing.title
      startField.stringValue = IntroCustomTimingStore.formatTime(timing.start)
      endField.stringValue = IntroCustomTimingStore.formatTime(timing.end)
      useCustomSwitch.state = timing.isEnabled ? .on : .off
      useCustomSwitch.isEnabled = true
      clearButton.isEnabled = true
    } else {
      startField.stringValue = ""
      endField.stringValue = ""
      useCustomSwitch.state = .off
      clearButton.isEnabled = false
    }
    statusLabel.isHidden = true
    updateAvailability()
  }

  private func updateAvailability() {
    let hasMedia = player.info.currentURL != nil && player.info.videoDuration != nil
    identifyButton.isEnabled = hasMedia
    useCustomSwitch.isEnabled = hasMedia
    let isEditingCustomTiming = hasMedia && useCustomSwitch.state == .on
    [seriesField, startField, endField, startNowButton, endNowButton, saveButton].forEach {
      $0.isEnabled = isEditingCustomTiming
    }
  }

  private func currentTime() -> String {
    IntroCustomTimingStore.formatTime(player.mpv.getDouble(MPVProperty.timePos))
  }

  @objc private func automaticChanged() {
    Preference.set(automaticSwitch.state == .on, for: .autoSkipIntro)
    player.mainWindow.skipIntroController.automaticPreferenceChanged()
  }

  @objc private func identifyEpisode(_ sender: NSButton) {
    player.mainWindow.skipIntroController.showIdentification(from: sender)
  }

  @objc private func offsetChanged(_ sender: NSControl) {
    let isStart = sender === startOffsetField || sender === startOffsetStepper
    let field = isStart ? startOffsetField : endOffsetField
    let stepper = isStart ? startOffsetStepper : endOffsetStepper
    let rawValue = sender === stepper ? stepper.doubleValue : field.doubleValue
    let value = min(10, max(-10, (rawValue * 2).rounded() / 2))
    Preference.set(Float(value), for: isStart ? .skipIntroStartOffset : .skipIntroEndOffset)
    updateOffsetControls(field, stepper: stepper, value: value)
  }

  private func updateOffsetControls(_ field: NSTextField, stepper: NSStepper, value: Double) {
    field.doubleValue = value
    stepper.doubleValue = value
    field.toolTip = String(format: "%+.1f s", value)
  }

  @objc private func useCustomChanged() {
    let isEnabled = useCustomSwitch.state == .on
    let hasStoredTiming = IntroCustomTimingStore.storedTiming(for: player.info.currentURL) != nil
    if hasStoredTiming {
      IntroCustomTimingStore.setEnabled(isEnabled, for: player.info.currentURL)
    }
    updateAvailability()
    let statusKey = isEnabled && !hasStoredTiming ? "skip_intro.custom.ready" :
      (isEnabled ? "skip_intro.custom.enabled" : "skip_intro.custom.disabled")
    showStatus(statusKey, isError: false)
    player.mainWindow.skipIntroController.resolveCurrentMedia()
  }

  @objc private func useCurrentTimeForStart() {
    startField.stringValue = currentTime()
  }

  @objc private func useCurrentTimeForEnd() {
    endField.stringValue = currentTime()
  }

  @objc private func saveCustomIntro() {
    let title = seriesField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty,
          let start = IntroCustomTimingStore.parseTime(startField.stringValue),
          let end = IntroCustomTimingStore.parseTime(endField.stringValue),
          let duration = player.info.videoDuration?.second,
          start >= 0, end > start, end <= duration else {
      showStatus("skip_intro.custom.invalid", isError: true)
      return
    }

    IntroCustomTimingStore.save(IntroCustomTiming(title: title, start: start, end: end), for: player.info.currentURL)
    useCustomSwitch.state = .on
    useCustomSwitch.isEnabled = true
    clearButton.isEnabled = true
    updateAvailability()
    showStatus("skip_intro.custom.saved", isError: false)
    player.mainWindow.skipIntroController.resolveCurrentMedia()
  }

  @objc private func clearCustomIntro() {
    IntroCustomTimingStore.remove(for: player.info.currentURL)
    startField.stringValue = ""
    endField.stringValue = ""
    useCustomSwitch.state = .off
    useCustomSwitch.isEnabled = player.info.currentURL != nil && player.info.videoDuration != nil
    clearButton.isEnabled = false
    showStatus("skip_intro.custom.cleared", isError: false)
    player.mainWindow.skipIntroController.resolveCurrentMedia()
  }

  private func showStatus(_ key: String, isError: Bool) {
    statusLabel.stringValue = NSLocalizedString(key, comment: key)
    statusLabel.textColor = isError ? .systemRed : .secondaryLabelColor
    statusLabel.isHidden = false
  }
}
