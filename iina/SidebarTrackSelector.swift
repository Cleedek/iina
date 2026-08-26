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
  private let trackType: MPVTrack.TrackType
  private unowned let player: PlayerCore

  private var tableView: NSTableView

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
    size(height: 98)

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
    return 26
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
      cell.textField?.textColor = row == 0 ? .secondaryLabelColor : .labelColor
      cell.textField?.stringValue = track?.infoString ?? Constants.String.trackNone
      cell.selectedIndicator.isHidden = !isChosen
    case .extractSubtitle:
      return makeExtractCell(for: track, at: row)
    default:
      break
    }
    return cell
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

    override init(frame frameRect: NSRect) {
      self.selectedIndicator = NSView()
      selectedIndicator.translatesAutoresizingMaskIntoConstraints = false
      super.init(frame: frameRect)

      let textField = NSTextField(labelWithString: "")
      textField.isSelectable = false
      textField.translatesAutoresizingMaskIntoConstraints = false
      textField.lineBreakMode = .byTruncatingMiddle
      addSubview(textField)
      textField.padding(.leading(12), .trailing).center(.y)
      self.textField = textField

      selectedIndicator.wantsLayer = true
      if let layer = selectedIndicator.layer {
        layer.backgroundColor = NSColor.controlAccentColor.cgColor
        layer.cornerRadius = 2
      }
      addSubview(selectedIndicator)
      selectedIndicator.padding(.leading, .vertical(5))
        .size(width: 4)
    }
    
    required init?(coder: NSCoder) {
      fatalError("init(coder:) has not been implemented")
    }
  }
}
