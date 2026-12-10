//
//  SidebarTrackSelector.swift
//  iina
//
//  Created by Hechen Li on 2026-06-14.
//  Copyright © 2026 lhc. All rights reserved.
//

class TrackSelector: NSScrollView, NSTableViewDelegate, NSTableViewDataSource {
  private static let noneRowHeight: CGFloat = 32
  private static let trackRowHeight: CGFloat = 44

  private let trackType: MPVTrack.TrackType
  private unowned let player: PlayerCore

  private var tableView: NSTableView
  private var selectorHeightConstraint: NSLayoutConstraint!

  init(_ trackType: MPVTrack.TrackType, player: PlayerCore, observedKeys: [Notification.Name]) {
    self.player = player
    self.trackType = trackType
    self.tableView = NSTableView()
    super.init(frame: .zero)

    tableView.delegate = self
    tableView.dataSource = self
    tableView.style = .plain

    tableView.addTableColumn(NSTableColumn(identifier: .trackName))
    if trackType == .sub || trackType == .secondSub {
      let extractColumn = NSTableColumn(identifier: .extractSubtitle)
      extractColumn.width = 28
      extractColumn.minWidth = 28
      extractColumn.maxWidth = 28
      extractColumn.resizingMask = []
      tableView.addTableColumn(extractColumn)
    }
    tableView.headerView = nil
    tableView.backgroundColor = .clear
    tableView.gridStyleMask = [.solidHorizontalGridLineMask]

    translatesAutoresizingMaskIntoConstraints = false
    documentView = tableView
    drawsBackground = false
    wantsLayer = true
    layer?.cornerRadius = 8
    // Upstream lets the selector be resized by dragging (the audio pane's split view). Cleedek's
    // subtitle panes instead set a fixed number of visible rows with `setVisibleTrackRows`.
    heightAnchor.constraint(greaterThanOrEqualToConstant: Self.height(forVisibleTrackRows: 1)).isActive = true
    heightAnchor.constraint(lessThanOrEqualToConstant: Self.height(forVisibleTrackRows: 10)).isActive = true
    let initialHeight = heightAnchor.constraint(equalToConstant: Self.height(forVisibleTrackRows: 3))
    initialHeight.priority = .init(200)
    initialHeight.isActive = true
    selectorHeightConstraint = heightAnchor.constraint(equalToConstant: Self.height(forVisibleTrackRows: 3))

    player.observe(.iinaTracklistChanged) { [weak self] _ in
      self?.tableView.reloadData()
    }
    for key in observedKeys {
      player.observe(key) { [weak self] _ in
        self?.tableView.reloadData()
      }
    }
  }
  
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
  
  func numberOfRows(in tableView: NSTableView) -> Int {
    return player.info.trackList(trackType).count + 1
  }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    return row == 0 ? Self.noneRowHeight : Self.trackRowHeight
  }

  func setVisibleTrackRows(_ count: Int) {
    selectorHeightConstraint.constant = Self.height(forVisibleTrackRows: count.clamped(to: 1...10))
    selectorHeightConstraint.isActive = true
    superview?.layoutSubtreeIfNeeded()
  }

  private static func height(forVisibleTrackRows count: Int) -> CGFloat {
    noneRowHeight + CGFloat(count) * trackRowHeight
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let trackList = player.info.trackList(trackType)
    guard let column = tableColumn, row <= trackList.count else { return nil }

    let track = row == 0 ? nil : trackList[at: row - 1]
    let selectedTrack = player.info.currentTrack(trackType)

    let columnID = column.identifier
    let identifier = NSUserInterfaceItemIdentifier("\(columnID.rawValue)Cell")

    let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? CellView ?? {
      let cell = CellView()
      cell.identifier = identifier
      return cell
    }()
    let isChosen = track == selectedTrack
    switch columnID {
    case .trackName:
      cell.selectedIndicator.isHidden = !isChosen
      if let track {
        cell.setTrack(title: displayTitle(for: track), detail: displayDetail(for: track), languageCode: track.lang)
      } else {
        cell.setEmptyTrack(title: Constants.String.trackNone)
      }
    case .extractSubtitle:
      return makeExtractCell(for: track, at: row)
    default:
      break
    }
    return cell
  }

  private func displayTitle(for track: MPVTrack) -> String {
    if let title = track.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
      return title
    }
    if let filename = track.externalFilename, !filename.isEmpty {
      return URL(fileURLWithPath: filename).lastPathComponent
    }
    return "\(track.idString) Subtitle"
  }

  private func displayDetail(for track: MPVTrack) -> String {
    var details: [String] = []
    if let lang = track.lang, lang != "und" {
      let language = Locale.current.localizedString(forLanguageCode: lang)
        ?? ISO639Helper.dictionary[lang]?.components(separatedBy: ";").first
      details.append(language ?? lang.uppercased())
    }
    if let codec = track.codec, !codec.isEmpty {
      details.append(codec.uppercased())
    }
    if track.isExternal {
      details.append(NSLocalizedString("External", comment: "An external media track"))
    }
    if track.isDefault {
      details.append(NSLocalizedString("quicksetting.item_default", comment: "Default"))
    }
    return details.joined(separator: " · ")
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    guard tableView.numberOfSelectedRows > 0 else { return }
    let trackId = if tableView.selectedRow > 0 {
      player.info.trackList(trackType)[tableView.selectedRow-1].id
    } else {
      0
    }
    player.setTrack(trackId, forType: trackType)
    tableView.deselectAll(nil)
  }

  private func makeExtractCell(for track: MPVTrack?, at row: Int) -> NSView {
    guard row > 0, let track else { return NSView() }

    let cell = NSTableCellView()
    let button = NSButton(
      image: NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)!,
      target: self,
      action: #selector(extractSubtitleAction(_:))
    )
    button.bezelStyle = .inline
    button.isBordered = false
    button.imagePosition = .imageOnly
    button.imageScaling = .scaleProportionallyDown
    button.contentTintColor = .secondaryLabelColor
    button.translatesAutoresizingMaskIntoConstraints = false
    button.tag = row - 1
    let hasSource = subtitleSource(for: track) != nil
    let canConvert = canConvertToSRT(track)
    button.isEnabled = hasSource && canConvert
    button.toolTip = if !hasSource {
      NSLocalizedString("sidebar.subtitle.download.source_unavailable", comment: "Subtitle source is unavailable")
    } else if !canConvert {
      NSLocalizedString("sidebar.subtitle.download.requires_ocr", comment: "Image subtitle requires OCR")
    } else {
      NSLocalizedString("sidebar.subtitle.download.tooltip", comment: "Download subtitle as SRT")
    }
    button.setAccessibilityLabel(button.toolTip)
    cell.addSubview(button)
    NSLayoutConstraint.activate([
      button.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
      button.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
      button.widthAnchor.constraint(equalToConstant: 16),
      button.heightAnchor.constraint(equalToConstant: 16),
    ])
    return cell
  }

  @objc private func extractSubtitleAction(_ sender: NSButton) {
    guard let track = player.info.trackList(trackType)[at: sender.tag],
          canConvertToSRT(track),
          let (sourceURL, streamIndex) = subtitleSource(for: track) else {
      Logger.log("Cannot download subtitle: its source is unavailable or it cannot be converted to SRT", level: .error)
      return
    }

    let baseName = if track.isExternal {
      sourceURL.deletingPathExtension().lastPathComponent
    } else {
      "\(sourceURL.deletingPathExtension().lastPathComponent).\(track.lang ?? "und").\(track.id)"
    }
    let title = NSLocalizedString("sidebar.subtitle.download.title", comment: "Download Subtitle")
    Utility.quickSavePanel(title: title, filename: "\(baseName).srt", types: ["srt"], sheetWindow: player.currentWindow) {
      [weak self] destinationURL in
      guard let self else { return }
      DispatchQueue.global(qos: .userInitiated).async {
        let temporaryURL = FileManager.default.temporaryDirectory
          .appendingPathComponent("IINA-Subtitle-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: temporaryURL) }

        let converted = FFmpegController.convertSubtitleToSRT(
          fromFile: sourceURL.path,
          streamIndex: streamIndex,
          toOutputPath: temporaryURL.path
        )
        do {
          guard converted else { throw SubtitleDownloadError.conversionFailed }
          let data = try Data(contentsOf: temporaryURL)
          try data.write(to: destinationURL, options: .atomic)
          DispatchQueue.main.async {
            self.player.sendOSD(.custom(String(
              format: NSLocalizedString("osd.subtitle.downloaded", comment: "Subtitle saved as %@"),
              destinationURL.lastPathComponent
            )))
            Logger.log("Downloaded subtitle track \(track.id) as SRT to \(destinationURL.path)")
          }
        } catch {
          DispatchQueue.main.async {
            Logger.log("Failed to download subtitle track \(track.id): \(error.localizedDescription)", level: .error)
            Utility.showAlert("error_saving_file", arguments: [
              NSLocalizedString("track.sub", comment: "Subtitle"),
              NSLocalizedString("sidebar.subtitle.download.failed", comment: "The subtitle could not be converted to SRT.")
            ])
          }
        }
      }
    }
  }

  private func canConvertToSRT(_ track: MPVTrack) -> Bool {
    // Let FFmpeg inspect tracks whose codec metadata has not arrived yet. Known bitmap codecs
    // remain disabled without making the user discover the limitation through a failed export.
    guard let codec = track.codec else { return true }
    return FFmpegController.canConvertSubtitleToSRT(withCodecName: codec)
  }

  private func subtitleSource(for track: MPVTrack) -> (URL, Int32)? {
    if let filename = track.externalFilename, !filename.isEmpty {
      let url = URL(fileURLWithPath: filename)
      return FileManager.default.fileExists(atPath: url.path) ? (url, -1) : nil
    }
    guard !player.info.isNetworkResource,
          let sourceURL = player.info.currentURL,
          sourceURL.isFileURL,
          let ffIndex = track.ffIndex else { return nil }
    return (sourceURL, Int32(ffIndex))
  }

  private enum SubtitleDownloadError: Error {
    case conversionFailed
  }

  private func makeCell(identifier: NSUserInterfaceItemIdentifier, columnID: NSUserInterfaceItemIdentifier) -> CellView {
    let cell = CellView()
    cell.identifier = identifier
    return cell
  }

  private class CellView: NSTableCellView {
    var selectedIndicator: NSView
    private let titleLabel: NSTextField
    private let detailLabel: NSTextField
    private let languageBadge: NSView
    private let languageLabel: NSTextField
    private var titleTopConstraint: NSLayoutConstraint!

    override init(frame frameRect: NSRect) {
      self.selectedIndicator = NSView()
      self.titleLabel = NSTextField(labelWithString: "")
      self.detailLabel = NSTextField(labelWithString: "")
      self.languageBadge = NSView()
      self.languageLabel = NSTextField(labelWithString: "")
      selectedIndicator.translatesAutoresizingMaskIntoConstraints = false
      super.init(frame: frameRect)

      titleLabel.isSelectable = false
      titleLabel.lineBreakMode = .byTruncatingMiddle
      titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      titleLabel.translatesAutoresizingMaskIntoConstraints = false
      addSubview(titleLabel)
      self.textField = titleLabel

      detailLabel.font = .systemFont(ofSize: 11)
      detailLabel.textColor = .secondaryLabelColor
      detailLabel.lineBreakMode = .byTruncatingTail
      detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      detailLabel.translatesAutoresizingMaskIntoConstraints = false
      addSubview(detailLabel)

      languageBadge.wantsLayer = true
      languageBadge.layer?.backgroundColor = NSColor.controlColor.cgColor
      languageBadge.layer?.cornerRadius = 4
      languageBadge.translatesAutoresizingMaskIntoConstraints = false
      addSubview(languageBadge)

      languageLabel.font = .systemFont(ofSize: 10, weight: .medium)
      languageLabel.textColor = .secondaryLabelColor
      languageLabel.translatesAutoresizingMaskIntoConstraints = false
      languageBadge.addSubview(languageLabel)

      selectedIndicator.wantsLayer = true
      if let layer = selectedIndicator.layer {
        layer.backgroundColor = NSColor.controlAccentColor.cgColor
        layer.cornerRadius = 2
      }
      addSubview(selectedIndicator)
      selectedIndicator.padding(.leading, .vertical(5))
        .size(width: 4)

      titleTopConstraint = titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 5)
      NSLayoutConstraint.activate([
        titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
        titleTopConstraint,
        titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: languageBadge.leadingAnchor, constant: -8),
        detailLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
        detailLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 1),
        detailLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
        languageBadge.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
        languageBadge.centerYAnchor.constraint(equalTo: centerYAnchor),
        languageLabel.leadingAnchor.constraint(equalTo: languageBadge.leadingAnchor, constant: 5),
        languageLabel.trailingAnchor.constraint(equalTo: languageBadge.trailingAnchor, constant: -5),
        languageLabel.topAnchor.constraint(equalTo: languageBadge.topAnchor, constant: 2),
        languageLabel.bottomAnchor.constraint(equalTo: languageBadge.bottomAnchor, constant: -2),
      ])
    }

    func setTrack(title: String, detail: String, languageCode: String?) {
      titleTopConstraint.constant = 5
      titleLabel.stringValue = title
      titleLabel.textColor = .labelColor
      detailLabel.stringValue = detail
      detailLabel.isHidden = detail.isEmpty
      if let languageCode, languageCode != "und", !languageCode.isEmpty {
        languageLabel.stringValue = languageCode.uppercased()
        languageBadge.isHidden = false
      } else {
        languageBadge.isHidden = true
      }
    }

    func setEmptyTrack(title: String) {
      titleTopConstraint.constant = 7
      titleLabel.stringValue = title
      titleLabel.textColor = .secondaryLabelColor
      detailLabel.stringValue = ""
      detailLabel.isHidden = true
      languageBadge.isHidden = true
    }
    
    required init?(coder: NSCoder) {
      fatalError("init(coder:) has not been implemented")
    }
  }
}

class ColoredView: NSView {
  let color: NSColor
  let cornerRadius: CGFloat

  init(color: NSColor, cornerRadius: CGFloat = 0) {
    self.color = color
    self.cornerRadius = cornerRadius
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func draw(_ dirtyRect: NSRect) {
    color.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
  }
}
