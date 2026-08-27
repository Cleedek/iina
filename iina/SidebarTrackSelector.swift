//
//  SidebarTrackSelector.swift
//  iina
//
//  Created by Hechen Li on 2026-06-14.
//  Copyright © 2026 lhc. All rights reserved.
//

fileprivate extension NSUserInterfaceItemIdentifier {
//  static let selected = NSUserInterfaceItemIdentifier("selected")
//  static let trackName = NSUserInterfaceItemIdentifier("trackName")
}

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
    selectorHeightConstraint = heightAnchor.constraint(equalToConstant: Self.height(forVisibleTrackRows: 3))
    selectorHeightConstraint.isActive = true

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

    let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? CellView
      ?? makeCell(identifier: identifier, columnID: columnID)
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
    guard row > 0, let track, !track.isExternal else { return NSView() }

    let cell = NSTableCellView()
    let button = NSButton(
      image: NSImage(named: NSImage.shareTemplateName)!,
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
    button.toolTip = "Extract subtitle to file"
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
          !track.isExternal,
          let videoURL = player.info.currentURL,
          !player.info.isNetworkResource,
          let ffIndex = track.ffIndex else {
      Logger.log("Cannot extract subtitle: track or ff-index is unavailable", level: .error)
      return
    }

    let fileExtension: String
    switch track.codec?.lowercased() {
    case "subrip", "srt", "mov_text", "tx3g": fileExtension = "srt"
    case "ass", "ssa": fileExtension = "ass"
    case "webvtt", "vtt": fileExtension = "vtt"
    case "dvd_subtitle", "dvdsub": fileExtension = "sub"
    case "hdmv_pgs_subtitle", "pgssub": fileExtension = "sup"
    default: fileExtension = "srt"
    }

    let outputName = "\(videoURL.deletingPathExtension().lastPathComponent).\(track.lang ?? "und").\(track.id).\(fileExtension)"
    let outputURL = videoURL.deletingLastPathComponent().appendingPathComponent(outputName)

    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      guard let self else { return }
      let success = FFmpegController.extractSubtitle(
        fromFile: videoURL.path,
        streamIndex: Int32(ffIndex),
        toOutputPath: outputURL.path
      )
      DispatchQueue.main.async {
        if success {
          self.player.sendOSD(.custom("Subtitle extracted: \(outputName)"))
          Logger.log("Extracted subtitle track \(track.id) to \(outputURL.path)")
        } else {
          Logger.log("Failed to extract subtitle track \(track.id)", level: .error)
          let alert = NSAlert()
          alert.messageText = "Subtitle Extraction Failed"
          alert.informativeText = "Could not extract this subtitle track. Its codec may not support direct extraction."
          alert.alertStyle = .warning
          alert.addButton(withTitle: NSLocalizedString("general.ok", comment: "OK"))
          if let window = self.player.currentWindow {
            alert.beginSheetModal(for: window)
          } else {
            alert.runModal()
          }
        }
      }
    }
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
