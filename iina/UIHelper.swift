//
//  UIHelper.swift
//  iina
//
//  Created by Hechen Li on 2026-06-03.
//  Copyright © 2026 lhc. All rights reserved.
//


class UIHelper {
  static let shared = UIHelper()
  /// Cleedek: colour of selected states, chosen in Settings > Interface > Accent Color.
  static var accentSelectionColor: NSColor { AccentColorChoice.current.color }

  var table: String?
  var scope: String?

  init(table: String? = nil, scope: String? = nil) {
    self.table = table
    self.scope = scope
  }

  func button(_ key: String, target: NSObject? = nil, action: Selector? = nil) -> NSButton {
    let btn = NSButton(title: localized(key), target: nil, action: nil)
    btn.translatesAutoresizingMaskIntoConstraints = false
    btn.target = target
    btn.action = action
    return btn
  }

  func input(bindTo key: Preference.Key, fixedAlignmentRect: Bool = true, isFixedSize: Bool = true,
             range: ClosedRange<Double>? = nil, allowsFloats: Bool = false) -> NSTextField {
    let input = fixedAlignmentRect ? TextFieldWithFixedAlignmentRect() : NSTextField()
    input.translatesAutoresizingMaskIntoConstraints = false
    input.bezelStyle = .roundedBezel
    input.bind(.value, to: UserDefaults.standard, withKeyPath: key.rawValue)
    if isFixedSize {
      input.size(width: 48, height: 25)
    }
    if let range {
      let formatter = NumberFormatter()
      formatter.allowsFloats = allowsFloats
      formatter.usesGroupingSeparator = false
      formatter.minimum = NSNumber(value: range.lowerBound)
      formatter.maximum = NSNumber(value: range.upperBound)
      formatter.numberStyle = .decimal
      input.formatter = formatter
    }
    return input
  }

  func textInput(value: String = "", width: CGFloat = 64) -> NSTextField {
    let textField = NSTextField()
    textField.stringValue = value
    textField.controlSize = .small
    textField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    textField.size(width: width)
    return textField
  }

  func label(_ key: String, wrapping: Bool = false, font: NSFont? = nil, isSmall: Bool = false, isSecondary: Bool = false, canCompress: Bool = true) -> NSTextField {
    let textField = if wrapping {
      NSTextField(wrappingLabelWithString: localized(key))
    } else {
      NSTextField(labelWithString: localized(key))
    }
    textField.translatesAutoresizingMaskIntoConstraints = false
    if isSmall {
      textField.controlSize = .small
      textField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    }
    if isSecondary {
      textField.textColor = .secondaryLabelColor
    }
    if let font {
      textField.font = font
    }
    if canCompress {
      textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      textField.allowsDefaultTighteningForTruncation = true
      textField.lineBreakMode = .byTruncatingTail
    }
    return textField
  }

  func toggleButton(bindTo key: Preference.Key, size: NSControl.ControlSize = .regular, inverted: Bool = false) -> NSSwitch {
    let btn = NSSwitch()
    btn.controlSize = size
    let opt: [NSBindingOption : Any] = inverted ? [
      .valueTransformerName: NSValueTransformerName(rawValue: "NSNegateBoolean")
    ] : [:]
    btn.bind(.value, to: UserDefaults.standard, withKeyPath: key.rawValue, options: opt)
    return btn
  }

  func colorWell(bindTo key: Preference.Key) -> NSColorWell {
    let colorWell = NSColorWell()
    colorWell.translatesAutoresizingMaskIntoConstraints = false
    if #available(macOS 13.0, *) {
      colorWell.colorWellStyle = .expanded
    } else {
      colorWell.size(width: 30)
    }
    colorWell.size(height: 24)
    colorWell.bind(.value, to: UserDefaults.standard,
                   withKeyPath: key.rawValue,
                   options: [.valueTransformer: MPVColorStringTransformer()])
    return colorWell
  }

  func hStack(align: NSLayoutConstraint.Attribute = .centerY, spacing: CGFloat = 8, _ views: NSView...) -> NSStackView {
    return hStack(align: align, spacing: LayoutValue(spacing), views)
  }

  func hStack(align: NSLayoutConstraint.Attribute = .centerY, spacing: CGFloat = 8, _ views: [NSView]) -> NSStackView {
    return hStack(align: align, spacing: LayoutValue(spacing), views)
  }

  func hStack(align: NSLayoutConstraint.Attribute = .centerY, spacing: LayoutValue, _ views: NSView...) -> NSStackView {
    return hStack(align: align, spacing: spacing, views)
  }

  func hStack(align: NSLayoutConstraint.Attribute = .centerY, spacing: LayoutValue, _ views: [NSView]) -> NSStackView {
    let stackView = NSStackView(views: views)
    stackView.translatesAutoresizingMaskIntoConstraints = false
    stackView.orientation = .horizontal
    stackView.alignment = align
    spacing.use { [weak stackView] in
      stackView?.spacing = $0
    }
    return stackView
  }

  func vStack(align: NSLayoutConstraint.Attribute = .leading, spacing: CGFloat = 8, wantsToGrow: Bool = false, _ views: NSView...) -> NSStackView {
    return vStack(align: align, spacing: LayoutValue(spacing), wantsToGrow: wantsToGrow, views)
  }

  func vStack(align: NSLayoutConstraint.Attribute = .leading, spacing: CGFloat = 8, wantsToGrow: Bool = false, _ views: [NSView]) -> NSStackView {
    return vStack(align: align, spacing: LayoutValue(spacing), wantsToGrow: wantsToGrow, views)
  }

  func vStack(align: NSLayoutConstraint.Attribute = .leading, spacing: LayoutValue, wantsToGrow: Bool = false, _ views: NSView...) -> NSStackView {
    return vStack(align: align, spacing: spacing, wantsToGrow: wantsToGrow, views)
  }

  func vStack(align: NSLayoutConstraint.Attribute = .leading, spacing: LayoutValue, wantsToGrow: Bool = false, _ views: [NSView]) -> NSStackView {
    let stackView = NSStackView(views: views)
    stackView.translatesAutoresizingMaskIntoConstraints = false
    stackView.orientation = .vertical
    stackView.alignment = align
    spacing.use { [weak stackView] in
      stackView?.spacing = $0
    }
    if wantsToGrow {
      stackView.setHuggingPriority(.init(100), for: .horizontal)
    }
    return stackView
  }

  func space(width: CGFloat = 0, height: CGFloat = 0) -> NSView {
    let view = NSView()
    view.size(width: width, height: height)
    return view
  }

  func flexibleSpace(_ minWidth: CGFloat = 8) -> NSView {
    let view = NSView()
    view.translatesAutoresizingMaskIntoConstraints = false
    view.size(height: 0)
    view.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true
    view.setContentHuggingPriority(.defaultLow, for: .horizontal)
    return view
  }

  func separator() -> NSBox {
    let box = NSBox(frame: .zero)
    box.translatesAutoresizingMaskIntoConstraints = false
    box.boxType = .separator
    return box
  }

  func image(_ symbol: String..., size: CGFloat = 16, width: CGFloat? = nil, height: CGFloat? = nil,
             config: NSImage.SymbolConfiguration? = nil, scaleUp: Bool = false) -> NSImageView {
    image(
      .sf(symbol, withConfiguration: config) ?? NSImage(named: .init(symbol[0])),
      size: size, width: width, height: height, scaleUp: scaleUp
    )
  }

  func image(_ image: NSImage?, size: CGFloat = 16, width: CGFloat? = nil, height: CGFloat? = nil, scaleUp: Bool = true) -> NSImageView {
    let imageView = NSImageView(image: image ?? .sf("square.split.diagonal.2x2")!)
    imageView.imageScaling = scaleUp ? .scaleProportionallyUpOrDown : .scaleProportionallyDown
    imageView.size(width: width ?? size, height: height ?? size)
    return imageView
  }

  func localized(_ key: String, _ args: String...) -> String {
    let key = if let scope { "\(scope).\(key)" } else { key }
    let format = NSLocalizedString(key, tableName: table, comment: key)
    let val = args.isEmpty ? format : String(format: format, arguments: args)
    if val == key {
      let verbatimVal = NSLocalizedString(key, tableName: "VerbatimStrings", comment: key)
      if verbatimVal != key {
        return verbatimVal
      }
    }
    return val
  }

  class TextFieldWithFixedAlignmentRect: NSTextField {
    override func frame(forAlignmentRect alignmentRect: NSRect) -> NSRect {
      return alignmentRect
    }
  }
}

/// Cleedek: the colour used for selected states. `neutral` is the original near-white Cleedek look,
/// `system` follows the accent colour chosen in macOS System Settings, the rest are Apple's system colours.
enum AccentColorChoice: String, CaseIterable {
  case neutral, system, blue, purple, pink, red, orange, yellow, green

  static var current: AccentColorChoice {
    Preference.string(for: .accentColor).flatMap(AccentColorChoice.init(rawValue:)) ?? .neutral
  }

  /// The colour of selected states. Apple's colours are lightened where needed to keep text on them
  /// readable, see `readableFill(_:)`.
  var color: NSColor {
    switch self {
    case .neutral: return NSColor(white: 0.96, alpha: 1)
    case .system: return .controlAccentColor
    case .blue: return Self.readableFill(.systemBlue)
    case .purple: return Self.readableFill(.systemPurple)
    case .pink: return Self.readableFill(.systemPink)
    case .red: return Self.readableFill(.systemRed)
    case .orange: return Self.readableFill(.systemOrange)
    case .yellow: return Self.readableFill(.systemYellow)
    case .green: return Self.readableFill(.systemGreen)
    }
  }

  var title: String {
    NSLocalizedString("accent_color.\(rawValue)", comment: rawValue.capitalized)
  }

  /// The colour for AppKit's own controls (switches, list selections, sliders, checkboxes), or `nil`
  /// to leave them in the macOS accent colour. Neutral keeps it too: a near-white switch would hide its
  /// white knob.
  private var appKitAccentColor: NSColor? {
    switch self {
    case .neutral, .system: return nil
    default: return color
    }
  }

  /// Hands the current choice to AppKit's own controls. AppKit has no public way to change the app's
  /// accent colour while it runs, so this uses the private `_setAccentColor:`; if a future macOS drops
  /// it, those controls simply keep the macOS accent colour. macOS only honours an app's accent colour
  /// while System Settings > Appearance > Theme Color is Multicolor.
  static func applyToAppKit() {
    let setter = NSSelectorFromString("_setAccentColor:")
    guard NSApp.responds(to: setter) else { return }
    NSApp.perform(setter, with: current.appKitAccentColor)
    refreshSwitches(in: NSApp.windows.compactMap(\.contentView))
  }

  /// A switch keeps the accent colour it was first drawn in. Dropping its private look object (the
  /// private `_setVisualProvider:`) makes AppKit build a new one in the current colour; the switch keeps
  /// working (tested on macOS 27.2). Checkboxes and sliders keep their colour until IINA restarts.
  /// Windows are covered by `applyToAppKit()`; views kept outside a window (cached Settings pages,
  /// hidden sidebar tabs) are passed in by their owners when `.iinaAccentColorChanged` is posted.
  static func refreshSwitches(in views: [NSView]) {
    let reset = NSSelectorFromString("_setVisualProvider:")
    guard NSSwitch.instancesRespond(to: reset) else { return }
    func refresh(_ view: NSView) {
      if let control = view as? NSSwitch {
        control.perform(reset, with: nil)
        control.needsDisplay = true
      }
      view.subviews.forEach(refresh)
    }
    views.forEach(refresh)
  }

  /// Apple's colour, resolved per appearance. If white text on it would fall below 3:1 contrast (the
  /// WCAG minimum for large text and controls), it is lightened just past the point where AppKit draws
  /// black text on it instead, see `NSColor.textColorOnFill`.
  private static func readableFill(_ base: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
      var color = base
      appearance.performAsCurrentDrawingAppearance { color = base.usingColorSpace(.sRGB) ?? base }
      guard 1.05 / (color.relativeLuminance + 0.05) < 3 else { return color }
      var lightened = color
      var fraction: CGFloat = 0
      while lightened.relativeLuminance < 0.52, fraction < 1 {
        fraction += 0.02
        lightened = color.blended(withFraction: fraction, of: .white) ?? color
      }
      return lightened
    }
  }
}

extension NSColor {
  /// Cleedek: WCAG relative luminance (0 black, 1 white), resolved in the current drawing appearance.
  var relativeLuminance: CGFloat {
    guard let rgb = usingColorSpace(.sRGB) else { return 0 }
    func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
  }

  /// Cleedek: black or white for text and icons drawn on this colour, by the rule AppKit uses for the
  /// text of selected segments (black once the fill is brighter than about half luminance, measured on
  /// macOS 27), so our own selections match AppKit's.
  var textColorOnFill: NSColor { relativeLuminance > 0.5 ? .black : .white }
}

/// The app's segmented-control treatment: the selected segment uses the accent colour chosen in
/// Settings (near-white by default). AppKit picks the text colour on it, see `NSColor.textColorOnFill`.
class AccentSegmentedControl: NSSegmentedControl {
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    observeAccentColor()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    observeAccentColor()
  }

  private func observeAccentColor() {
    applyAccentColor()
    NotificationCenter.default.addObserver(self, selector: #selector(applyAccentColor),
                                           name: .iinaAccentColorChanged, object: nil)
  }

  @objc private func applyAccentColor() {
    selectedSegmentBezelColor = UIHelper.accentSelectionColor
  }
}

@objc(MPVColorStringTransformer) class MPVColorStringTransformer: ValueTransformer {

  static override func allowsReverseTransformation() -> Bool {
    return true
  }

  static override func transformedValueClass() -> AnyClass {
    return NSString.self
  }

  // Serializes an NSColor to an mpv-recognized string
  override func transformedValue(_ value: Any?) -> Any? {
    guard let mpvColorString = value as? NSString else { return nil }
    return NSColor(mpvColorString: String(mpvColorString))
  }

  override func reverseTransformedValue(_ value: Any?) -> Any? {
    guard let color = value as? NSColor else { return nil }
    return color.usingColorSpace(.deviceRGB)!.mpvColorString
  }
}
