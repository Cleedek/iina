//
//  SubChooseViewController.swift
//  iina
//
//  Created by Collider LI on 4/3/2018.
//  Copyright © 2018 lhc. All rights reserved.
//

import Cocoa

class SubChooseViewController: NSViewController {
  override var nibName: NSNib.Name {
    return NSNib.Name("SubChooseViewController")
  }

  @IBOutlet weak var tableView: NSTableView!
  @IBOutlet weak var downloadBtn: NSButton!
  @IBOutlet weak var cancelBtn: NSButton!
  @IBOutlet weak var instructionLabel: NSTextField!

  var subtitles: [OnlineSubtitle] = [] {
    didSet {
      let resultLanguages = subtitles.compactMap { $0.language ?? $0.getDescription().left.components(separatedBy: " ").first }
      let langs = Set(resultLanguages + searchLanguages)
      availableLanguages = Array(langs).sorted()
      if languageFilter != nil {
        setupLanguageSegmentedControl()
        setupAddLanguageMenu()
      }
      if isViewLoaded {
        updateFilteredItems()
      } else {
        filteredSubtitles = subtitles
      }
    }
  }

  var filteredSubtitles: [OnlineSubtitle] = []

  var userDoneAction: (([OnlineSubtitle]) -> Void)?
  var userCanceledAction: (() -> Void)?
  var languageAddedAction: ((String) -> Void)? {
    didSet {
      guard isViewLoaded else { return }
      setupAddLanguageMenu()
    }
  }
  var languageRemovedAction: ((String) -> Void)?

  /// Languages included in the provider query, even when a query returned no rows for one of them.
  var searchLanguages: [String] = [] {
    didSet {
      guard isViewLoaded else { return }
      let resultLanguages = subtitles.compactMap { $0.language }
      availableLanguages = Array(Set(resultLanguages + searchLanguages)).sorted()
      setupLanguageSegmentedControl()
      setupAddLanguageMenu()
    }
  }

  var supportedLanguages: [String] = [] {
    didSet {
      guard isViewLoaded else { return }
      setupAddLanguageMenu()
    }
  }

  var isSearching = false {
    didSet {
      guard isViewLoaded else { return }
      isSearching ? searchProgress.startAnimation(nil) : searchProgress.stopAnimation(nil)
      addLanguageButton.isEnabled = !isSearching
      downloadBtn.isEnabled = !isSearching && tableView.selectedRow != -1
    }
  }

  var context: Any?

  private var searchField: NSSearchField!
  private var sortMenu: NSPopUpButton!

  var searchTerm: String?

  private var languageFilter: NSSegmentedControl!
  private var addLanguageButton: NSPopUpButton!
  private var searchProgress: NSProgressIndicator!
  private var rowStepper: NSStepper!
  private var rowLabel: NSTextField!
  private var availableLanguages: [String] = []

  private enum SortOrder: Int {
    case relevance = 0
    case newest = 1
    case oldest = 2
    case downloads = 3
  }

  override func viewDidLoad() {
    // 1. Basic Setup (Allow IINA to manage view frame for windowed mode compatibility)
    tableView.delegate = self
    tableView.dataSource = self
    tableView.target = self
    tableView.doubleAction = #selector(downloadBtnAction(_:))

    // 2. Create Search UI
    searchField = NSSearchField()
    searchField.placeholderString = NSLocalizedString("Filter subtitles...", comment: "")
    searchField.target = self
    searchField.action = #selector(updateFilteredItems)
    searchField.translatesAutoresizingMaskIntoConstraints = false
    
    // Style search field to be less rounded (4px corner radius)
    if let searchCell = searchField.cell as? NSSearchFieldCell {
      searchCell.bezelStyle = .squareBezel
      searchField.wantsLayer = true
      searchField.layer?.cornerRadius = 4
    }
    view.addSubview(searchField)

    // Restore Sorting Dropdown
    sortMenu = NSPopUpButton()
    sortMenu.addItems(withTitles: [
      NSLocalizedString("Relevance", comment: ""),
      NSLocalizedString("Newest First", comment: ""),
      NSLocalizedString("Oldest First", comment: ""),
      NSLocalizedString("Most Downloaded", comment: "")
    ])
    sortMenu.translatesAutoresizingMaskIntoConstraints = false
    sortMenu.action = #selector(sortMenuAction(_:))
    view.addSubview(sortMenu)

    // 3. Deactivate conflicting XIB constraints
    let repositioningViews: Set<NSView> = Set([instructionLabel, tableView.enclosingScrollView, downloadBtn, cancelBtn].compactMap { $0 })
    view.constraints.forEach { constraint in
      if let first = constraint.firstItem as? NSView, repositioningViews.contains(first) {
        constraint.isActive = false
      }
      if let second = constraint.secondItem as? NSView, repositioningViews.contains(second) {
        constraint.isActive = false
      }
    }

    // 4. Create Language Filter (Chips)
    languageFilter = NSSegmentedControl()
    languageFilter.segmentStyle = .roundRect
    languageFilter.trackingMode = .selectOne
    languageFilter.translatesAutoresizingMaskIntoConstraints = false
    languageFilter.target = self
    languageFilter.action = #selector(languageFilterAction(_:))
    let doubleClickRecognizer = NSClickGestureRecognizer(target: self, action: #selector(languageFilterDoubleClick(_:)))
    doubleClickRecognizer.numberOfClicksRequired = 2
    languageFilter.addGestureRecognizer(doubleClickRecognizer)
    view.addSubview(languageFilter)

    addLanguageButton = NSPopUpButton(frame: .zero, pullsDown: false)
    addLanguageButton.bezelStyle = .rounded
    addLanguageButton.controlSize = .small
    addLanguageButton.target = self
    addLanguageButton.action = #selector(addLanguageAction(_:))
    addLanguageButton.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(addLanguageButton)

    searchProgress = NSProgressIndicator()
    searchProgress.style = .spinning
    searchProgress.controlSize = .small
    searchProgress.isDisplayedWhenStopped = false
    searchProgress.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(searchProgress)

    // 5. Create Row Stepper & Label
    rowStepper = NSStepper()
    rowStepper.minValue = 1
    rowStepper.maxValue = 20
    rowStepper.increment = 1
    rowStepper.doubleValue = Double(Preference.integer(for: .onlineSubRowCount))
    rowStepper.target = self
    rowStepper.action = #selector(rowStepperAction(_:))
    rowStepper.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(rowStepper)

    rowLabel = NSTextField(labelWithString: "Rows: \(rowStepper.integerValue)")
    rowLabel.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(rowLabel)

    // 6. Layout
    downloadBtn.translatesAutoresizingMaskIntoConstraints = false
    cancelBtn.translatesAutoresizingMaskIntoConstraints = false
    instructionLabel.isHidden = true

    NSLayoutConstraint.activate([
      // First Row: Search, Stepper, Label, Sort
      searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
      searchField.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
      searchField.heightAnchor.constraint(equalToConstant: 24),
      
      rowStepper.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 8),
      rowStepper.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
      
      rowLabel.leadingAnchor.constraint(equalTo: rowStepper.trailingAnchor, constant: 4),
      rowLabel.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),

      sortMenu.leadingAnchor.constraint(equalTo: rowLabel.trailingAnchor, constant: 8),
      sortMenu.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
      sortMenu.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
      sortMenu.widthAnchor.constraint(equalToConstant: 130),

      // Second Row: Language Filter
      languageFilter.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
      languageFilter.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
      languageFilter.heightAnchor.constraint(equalToConstant: 24),

      addLanguageButton.leadingAnchor.constraint(greaterThanOrEqualTo: languageFilter.trailingAnchor, constant: 8),
      addLanguageButton.centerYAnchor.constraint(equalTo: languageFilter.centerYAnchor),
      addLanguageButton.heightAnchor.constraint(equalToConstant: 24),

      searchProgress.leadingAnchor.constraint(equalTo: addLanguageButton.trailingAnchor, constant: 8),
      searchProgress.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      searchProgress.centerYAnchor.constraint(equalTo: languageFilter.centerYAnchor),
      searchProgress.widthAnchor.constraint(equalToConstant: 16),

      // Buttons (Bottom right)
      downloadBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
      downloadBtn.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),
      cancelBtn.trailingAnchor.constraint(equalTo: downloadBtn.leadingAnchor, constant: -12),
      cancelBtn.centerYAnchor.constraint(equalTo: downloadBtn.centerYAnchor)
    ])

    if let scrollView = tableView.enclosingScrollView {
      scrollView.translatesAutoresizingMaskIntoConstraints = false
      // Keep the 4px radius inside the results card
      scrollView.wantsLayer = true
      scrollView.layer?.cornerRadius = 4
      NSLayoutConstraint.activate([
        scrollView.topAnchor.constraint(equalTo: languageFilter.bottomAnchor, constant: 8),
        scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
        scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
        scrollView.bottomAnchor.constraint(equalTo: downloadBtn.topAnchor, constant: -12),
        scrollView.heightAnchor.constraint(equalToConstant: CGFloat(rowStepper.integerValue * 50))
      ])
    }

    setupLanguageSegmentedControl()
    setupAddLanguageMenu()
    updateFilteredItems()
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    // Focused
    searchField.becomeFirstResponder()
  }

  private func setupLanguageSegmentedControl() {
    let savedFilter = Preference.string(for: .onlineSubLanguageFilter) ?? "All"
    languageFilter.segmentCount = availableLanguages.count + 1
    
    languageFilter.setLabel(NSLocalizedString("All", comment: ""), forSegment: 0)
    var selectedSegment = 0
    
    for (i, lang) in availableLanguages.enumerated() {
      let index = i + 1
      languageFilter.setLabel(languageDisplayName(for: lang), forSegment: index)
      languageFilter.setToolTip("\(languageDisplayName(for: lang)) (\(lang))", forSegment: index)
      if lang == savedFilter {
        selectedSegment = index
      }
    }
    languageFilter.selectedSegment = selectedSegment
  }

  private func setupAddLanguageMenu() {
    guard addLanguageButton != nil else { return }
    let currentLanguages = Set(searchLanguages)
    let choices = supportedLanguages
      .filter { !currentLanguages.contains($0) }
      .sorted { languageDisplayName(for: $0).localizedCompare(languageDisplayName(for: $1)) == .orderedAscending }

    addLanguageButton.removeAllItems()
    addLanguageButton.addItem(withTitle: NSLocalizedString("+ Add Language", comment: "Add a language to an online subtitle search"))
    for code in choices {
      addLanguageButton.addItem(withTitle: "\(languageDisplayName(for: code)) (\(code))")
      addLanguageButton.lastItem?.representedObject = code
    }
    addLanguageButton.selectItem(at: 0)
    addLanguageButton.isHidden = languageAddedAction == nil || supportedLanguages.isEmpty
  }

  private func languageDisplayName(for code: String) -> String {
    if let localizedName = Locale.current.localizedString(forLanguageCode: code) {
      return localizedName.capitalized(with: Locale.current)
    }
    if let rawName = ISO639Helper.dictionary[code]?.components(separatedBy: ";").first {
      return rawName
    }
    return code.uppercased()
  }

  @objc private func addLanguageAction(_ sender: NSPopUpButton) {
    guard sender.indexOfSelectedItem > 0,
          let code = sender.selectedItem?.representedObject as? String else { return }
    sender.selectItem(at: 0)
    languageAddedAction?(code)
  }

  @objc private func languageFilterDoubleClick(_ recognizer: NSClickGestureRecognizer) {
    let selected = languageFilter.selectedSegment
    guard selected > 0, selected <= availableLanguages.count else { return }
    let code = availableLanguages[selected - 1]
    guard searchLanguages.contains(code), languageRemovedAction != nil else { return }

    let menu = NSMenu()
    let removeItem = NSMenuItem(
      title: NSLocalizedString("Remove Language", comment: "Remove a language from online subtitle search"),
      action: #selector(removeLanguageMenuAction(_:)),
      keyEquivalent: ""
    )
    removeItem.target = self
    removeItem.representedObject = code
    removeItem.isEnabled = searchLanguages.count > 1 && !isSearching
    menu.addItem(removeItem)
    menu.popUp(positioning: removeItem, at: recognizer.location(in: languageFilter), in: languageFilter)
  }

  @objc private func removeLanguageMenuAction(_ sender: NSMenuItem) {
    guard let code = sender.representedObject as? String else { return }
    if Preference.string(for: .onlineSubLanguageFilter) == code {
      Preference.set("All", for: .onlineSubLanguageFilter)
    }
    languageRemovedAction?(code)
  }

  @objc private func languageFilterAction(_ sender: Any) {
    let selected = languageFilter.selectedSegment
    let filter = selected == 0 ? "All" : availableLanguages[selected - 1]
    Preference.set(filter, for: .onlineSubLanguageFilter)
    updateFilteredItems()
  }

  @objc private func rowStepperAction(_ sender: Any) {
    let rows = rowStepper.integerValue
    rowLabel.stringValue = "Rows: \(rows)"
    Preference.set(rows, for: .onlineSubRowCount)
    
    // Update scrollview height constraint
    if let scrollView = tableView.enclosingScrollView {
      for constraint in scrollView.constraints {
        if constraint.firstAttribute == .height {
          constraint.constant = CGFloat(rows * 50)
        }
      }
    }
    
    // Force OSD stack view to re-layout since our intrinsic size changed
    view.invalidateIntrinsicContentSize()
    view.superview?.layoutSubtreeIfNeeded()
  }

  @objc private func sortMenuAction(_ sender: Any) {
    updateFilteredItems()
  }

  @objc func updateFilteredItems() {
    let query = searchField.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
    
    // 1. Language Filter
    var list = subtitles
    if languageFilter.segmentCount > 0 && languageFilter.selectedSegment > 0 {
      let selectedLang = availableLanguages[languageFilter.selectedSegment - 1]
      list = list.filter { sub in
        let lang = sub.language ?? sub.getDescription().left.components(separatedBy: " ").first
        return lang == selectedLang
      }
    }

    // 2. Search Query
    if !query.isEmpty {
      list = list.filter { sub in
        let (name, left, right) = sub.getDescription()
        return name.lowercased().contains(query)
          || left.lowercased().contains(query)
          || right.lowercased().contains(query)
      }
    }

    let target = searchTerm ?? ""
    let order = SortOrder(rawValue: sortMenu.indexOfSelectedItem) ?? .relevance

    switch order {
    case .relevance:
      list.sort { $0.matchScore(against: target) > $1.matchScore(against: target) }
    case .newest:
      list.sort { ($0.uploadDate ?? Date.distantPast) > ($1.uploadDate ?? Date.distantPast) }
    case .oldest:
      list.sort { ($0.uploadDate ?? Date.distantFuture) < ($1.uploadDate ?? Date.distantFuture) }
    case .downloads:
      list.sort { ($0.downloadCount ?? 0) > ($1.downloadCount ?? 0) }
    }
    
    filteredSubtitles = list
    tableView.reloadData()
    
    // Do not update instructionLabel.stringValue to avoid duplicate info
  }

  @IBAction func downloadBtnAction(_ sender: Any) {
    guard let userDoneAction = userDoneAction else { return }
    let selectedSubs = tableView.selectedRowIndexes.compactMap { index -> OnlineSubtitle? in
      return filteredSubtitles[index]
    }
    userDoneAction(selectedSubs)
    PlayerCore.active.hideOSD()
    context = nil
  }

  @IBAction func cancelBtnAction(_ sender: Any) {
    guard let userCanceledAction = userCanceledAction else { return }
    userCanceledAction()
    PlayerCore.active.hideOSD()
    context = nil
  }
}


extension SubChooseViewController: NSTableViewDelegate, NSTableViewDataSource {

  func numberOfRows(in tableView: NSTableView) -> Int {
    return filteredSubtitles.count
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let sub = filteredSubtitles[row]
    let cell = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "SubCell"), owner: self) as? NSTableCellView
    let (name, left, right) = sub.getDescription()
    cell?.objectValue = ["name": name, "left": left, "right": right]
    return cell
  }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    return 50
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    downloadBtn.isEnabled = tableView.selectedRow != -1
  }
}


extension SubChooseViewController: NSSearchFieldDelegate {
  func controlTextDidChange(_ obj: Notification) {
    updateFilteredItems()
    tableView.deselectAll(nil)
    downloadBtn.isEnabled = tableView.selectedRow != -1
  }
}
