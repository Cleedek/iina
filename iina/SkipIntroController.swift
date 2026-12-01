//
//  SkipIntroController.swift
//  iina
//
//  Created for IINA.
//

import Cocoa

private struct IntroMarker: Equatable {
  enum Source {
    case custom
    case chapter
    case skipDB
  }

  let start: Double
  let end: Double
  let source: Source
  let confidence: Double
}

private struct IntroTitleSearchResult: Decodable, Equatable {
  let imdbID: String
  let name: String
  let year: Int?

  enum CodingKeys: String, CodingKey {
    case imdbID = "imdb_id"
    case name
    case year
  }

  var displayName: String {
    if let year {
      return "\(name) (\(year))"
    }
    return name
  }
}

private final class IntroSkipService {
  enum Resolution {
    case marker(IntroMarker)
    case needsIdentification(IntroEpisodeIdentity?)
    case unavailable
  }

  private struct SearchResponse: Decodable {
    let local: [IntroTitleSearchResult]
  }

  private struct SegmentResponse: Decodable {
    struct Segments: Decodable {
      let intro: Segment?
    }

    struct Segment: Decodable {
      let startMS: Double
      let endMS: Double
      let match: String
      let confidence: Double

      enum CodingKeys: String, CodingKey {
        case startMS = "start_ms"
        case endMS = "end_ms"
        case match
        case confidence
      }
    }

    let segments: Segments
  }

  private let session: URLSession

  init() {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 12
    configuration.timeoutIntervalForResource = 20
    configuration.requestCachePolicy = .returnCacheDataElseLoad
    session = URLSession(configuration: configuration)
  }

  func resolve(url: URL?, duration: Double, chapters: [MPVChapter], completion: @escaping (Resolution) -> Void) {
    // User-entered ranges are authoritative. The stricter plausibility checks below are
    // intended only to reject suspicious chapter or database matches.
    if let custom = IntroCustomTimingStore.timing(for: url),
       custom.start >= 0, custom.end > custom.start, custom.end <= duration {
      completion(.marker(IntroMarker(start: custom.start, end: custom.end, source: .custom, confidence: 1)))
      return
    }

    if let marker = chapterMarker(from: chapters, duration: duration) {
      completion(.marker(marker))
      return
    }

    guard let identity = IntroEpisodeParser.episodeIdentity(from: url) else {
      completion(.needsIdentification(nil))
      return
    }

    if let imdbID = cachedIMDbID(for: identity.cacheKey) {
      fetchMarker(imdbID: imdbID, identity: identity, duration: duration) { result in
        switch result {
        case .success(let marker): completion(marker.map(Resolution.marker) ?? .unavailable)
        case .failure: completion(.needsIdentification(identity))
        }
      }
      return
    }

    searchTitles(query: identity.title) { [weak self] result in
      guard let self else { return }
      switch result {
      case .success(let titles):
        guard let title = self.bestAutomaticMatch(for: identity.title, in: titles) else {
          completion(.needsIdentification(identity))
          return
        }
        self.cache(imdbID: title.imdbID, for: identity.cacheKey)
        self.fetchMarker(imdbID: title.imdbID, identity: identity, duration: duration) { markerResult in
          switch markerResult {
          case .success(let marker): completion(marker.map(Resolution.marker) ?? .unavailable)
          case .failure: completion(.needsIdentification(identity))
          }
        }
      case .failure:
        completion(.needsIdentification(identity))
      }
    }
  }

  func searchTitles(query: String, completion: @escaping (Result<[IntroTitleSearchResult], Error>) -> Void) {
    guard var components = URLComponents(string: "https://skipdb.tv/api/titles/search") else {
      completion(.success([]))
      return
    }
    components.queryItems = [URLQueryItem(name: "q", value: query)]
    guard let url = components.url else {
      completion(.success([]))
      return
    }

    request(url, as: SearchResponse.self) { result in
      completion(result.map(\.local))
    }
  }

  func resolveManually(title: IntroTitleSearchResult,
                       identity: IntroEpisodeIdentity,
                       originalCacheKey: String,
                       duration: Double,
                       completion: @escaping (IntroMarker?) -> Void) {
    cache(imdbID: title.imdbID, for: originalCacheKey.isEmpty ? identity.cacheKey : originalCacheKey)
    cache(imdbID: title.imdbID, for: identity.cacheKey)
    fetchMarker(imdbID: title.imdbID, identity: identity, duration: duration) { result in
      completion(try? result.get())
    }
  }

  private func fetchMarker(imdbID: String,
                           identity: IntroEpisodeIdentity,
                           duration: Double,
                           completion: @escaping (Result<IntroMarker?, Error>) -> Void) {
    guard var components = URLComponents(string: "https://api.skipdb.tv/api/segments") else {
      completion(.success(nil))
      return
    }
    components.queryItems = [
      URLQueryItem(name: "imdb_id", value: imdbID),
      URLQueryItem(name: "season", value: String(identity.season)),
      URLQueryItem(name: "episode", value: String(identity.episode)),
      URLQueryItem(name: "duration", value: String(Int(duration.rounded())))
    ]
    guard let url = components.url else {
      completion(.success(nil))
      return
    }

    request(url, as: SegmentResponse.self) { result in
      completion(result.map { response in
        guard let intro = response.segments.intro,
              intro.confidence >= 0.75,
              intro.match == "exact" || intro.match == "shifted" else { return nil }
        let start = intro.startMS / 1000
        let end = intro.endMS / 1000
        guard Self.isPlausible(start: start, end: end, duration: duration) else { return nil }
        return IntroMarker(start: start, end: end, source: .skipDB, confidence: intro.confidence)
      })
    }
  }

  private func request<T: Decodable>(_ url: URL,
                                     as type: T.Type,
                                     completion: @escaping (Result<T, Error>) -> Void) {
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("IINA", forHTTPHeaderField: "User-Agent")
    session.dataTask(with: request) { data, response, error in
      let result: Result<T, Error>
      if let error {
        result = .failure(error)
      } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
        result = .failure(URLError(.badServerResponse))
      } else if let data {
        do {
          result = .success(try JSONDecoder().decode(T.self, from: data))
        } catch {
          result = .failure(error)
        }
      } else {
        result = .failure(URLError(.zeroByteResource))
      }
      DispatchQueue.main.async { completion(result) }
    }.resume()
  }

  private func chapterMarker(from chapters: [MPVChapter], duration: Double) -> IntroMarker? {
    let introNames = ["intro", "opening", "opening credits", "title sequence", "opening titles", "op"]
    for (index, chapter) in chapters.enumerated() {
      let normalized = IntroEpisodeParser.normalizedTitle(chapter.title)
      guard introNames.contains(normalized), index + 1 < chapters.count else { continue }
      let start = chapter.time.second
      let end = chapters[index + 1].time.second
      if Self.isPlausible(start: start, end: end, duration: duration) {
        return IntroMarker(start: start, end: end, source: .chapter, confidence: 1)
      }
    }
    return nil
  }

  private func bestAutomaticMatch(for query: String,
                                  in titles: [IntroTitleSearchResult]) -> IntroTitleSearchResult? {
    let normalizedQuery = IntroEpisodeParser.normalizedTitle(query)
    return titles.first { IntroEpisodeParser.normalizedTitle($0.name) == normalizedQuery }
  }

  private func cachedIMDbID(for key: String) -> String? {
    Preference.dictionary(for: .skipIntroTitleMappings)?[key] as? String
  }

  private func cache(imdbID: String, for key: String) {
    var mappings = Preference.dictionary(for: .skipIntroTitleMappings) ?? [:]
    mappings[key] = imdbID
    Preference.set(mappings, for: .skipIntroTitleMappings)
  }

  private static func isPlausible(start: Double, end: Double, duration: Double) -> Bool {
    let length = end - start
    return start >= 0 && length >= 5 && length <= 300 && end <= duration && end <= min(duration * 0.5, 900)
  }

}

final class SkipIntroController: NSObject {
  private static let identificationPromptDuration: TimeInterval = 3
  /// How long the Skip button stays up on its own when the intro begins. After that it only
  /// comes back together with the player controls, when the mouse moves over the video.
  private static let skipPromptDuration: TimeInterval = 5

  private unowned let player: PlayerCore
  private let service = IntroSkipService()
  private let overlay = SkipIntroOverlayView()
  private var marker: IntroMarker?
  private var identity: IntroEpisodeIdentity?
  private var timer: Timer?
  private var identificationHideTimer: Timer?
  private var identificationPromptDeadline: Date?
  private var skipPromptDeadline: Date?
  private var isPointerActive = false
  private var requestGeneration = 0
  private var didAutoSkip = false
  private var lastPosition: Double?
  private var identificationPopover: NSPopover?

  init(player: PlayerCore) {
    self.player = player
    super.init()
    overlay.skipAction = { [weak self] in self?.skipIntro() }
    overlay.identifyAction = { [weak self] sender in self?.showIdentification(from: sender) }
  }

  func install(in view: NSView) {
    view.addSubview(overlay)
    NSLayoutConstraint.activate([
      overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
      overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -28),
      overlay.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 28),
      overlay.topAnchor.constraint(greaterThanOrEqualTo: view.topAnchor, constant: 28)
    ])
    overlay.setShown(false, animated: false)
  }

  func reset() {
    requestGeneration += 1
    timer?.invalidate()
    timer = nil
    identificationHideTimer?.invalidate()
    identificationHideTimer = nil
    identificationPromptDeadline = nil
    skipPromptDeadline = nil
    marker = nil
    identity = nil
    didAutoSkip = false
    lastPosition = nil
    overlay.setShown(false, animated: false)
    identificationPopover?.close()
  }

  /// The overlay while it is on screen. The window keeps its controls up while the mouse rests
  /// on it, the same way it does for the control bar.
  var visibleOverlay: NSView? {
    overlay.isShown ? overlay : nil
  }

  /// Called by the window when the mouse moves over the video (the player controls appear).
  func pointerDidMove() {
    guard !isPointerActive else { return }
    isPointerActive = true
    if marker != nil { update() }
  }

  /// Called by the window when the mouse leaves it or rests long enough for the controls to hide.
  func pointerDidRest() {
    guard isPointerActive else { return }
    isPointerActive = false
    if marker != nil { update() }
  }

  func resolveCurrentMedia() {
    reset()
    guard !player.isInMiniPlayer,
          player.info.isAudio != .isAudio,
          let duration = player.info.videoDuration?.second,
          duration > 0 else { return }

    // Short clips are not useful candidates for database detection, but a user-entered range is
    // authoritative and should work regardless of the video's total duration.
    guard duration >= 300 || IntroCustomTimingStore.timing(for: player.info.currentURL) != nil else { return }

    let generation = requestGeneration
    identity = IntroEpisodeParser.episodeIdentity(from: player.info.currentURL)
    identificationPromptDeadline = Date().addingTimeInterval(Self.identificationPromptDuration)
    service.resolve(url: player.info.currentURL, duration: duration, chapters: player.info.chapters) { [weak self] result in
      guard let self, generation == self.requestGeneration else { return }
      switch result {
      case .marker(let marker):
        self.marker = marker
        self.startMonitoring()
      case .needsIdentification(let identity):
        self.identity = identity
        guard identity != nil || IntroEpisodeParser.isLikelyEpisode(self.player.info.currentURL) else { return }
        self.showTransientIdentification()
      case .unavailable:
        break
      }
    }
  }

  func appearanceChanged() {
    overlay.updateAppearance()
  }

  func automaticPreferenceChanged() {
    // Apply the setting synchronously. This both hides the manual control and skips immediately
    // when Automatic is enabled while playback is already inside the intro range.
    if Preference.bool(for: .autoSkipIntro), marker == nil {
      hideIdentification()
    }
    update()
  }

  private func showTransientIdentification() {
    guard !Preference.bool(for: .autoSkipIntro),
          let deadline = identificationPromptDeadline else { return }
    let remaining = deadline.timeIntervalSinceNow
    guard remaining > 0 else { return }

    overlay.showIdentification()
    identificationHideTimer?.invalidate()
    identificationHideTimer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
      self?.hideIdentification()
    }
    if let identificationHideTimer {
      RunLoop.main.add(identificationHideTimer, forMode: .common)
    }
  }

  private func hideIdentification() {
    identificationHideTimer?.invalidate()
    identificationHideTimer = nil
    identificationPromptDeadline = nil
    guard marker == nil else { return }
    overlay.setShown(false, animated: true)
  }

  private func startMonitoring() {
    timer?.invalidate()
    update()
    timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      self?.update()
    }
    if let timer {
      RunLoop.main.add(timer, forMode: .common)
    }
  }

  private func update() {
    guard player.info.state.active else {
      reset()
      return
    }
    let position = player.mpv.getDouble(MPVProperty.timePos)
    if let lastPosition, position < lastPosition - 1 {
      didAutoSkip = false
    }
    lastPosition = position
    if let marker {
      let automatic = Preference.bool(for: .autoSkipIntro)
      let start = effectiveStart(for: marker)
      let inSkipWindow = !automatic && position >= max(0, start - 3) && position < marker.end
      if inSkipWindow {
        // The countdown starts the first time the button appears and starts over only after
        // playback leaves the intro (for example a seek back to before it).
        let deadline = skipPromptDeadline ?? Date().addingTimeInterval(Self.skipPromptDuration)
        skipPromptDeadline = deadline
        overlay.showSkip(visible: isPointerActive || Date() < deadline)
      } else {
        skipPromptDeadline = nil
        overlay.showSkip(visible: false)
      }
      if position >= start && position < marker.end {
        if automatic, !didAutoSkip {
          didAutoSkip = true
          skipIntro()
        }
      } else {
        didAutoSkip = false
      }
    }
  }

  private func skipIntro() {
    guard let marker else { return }
    let offset = Double(Preference.float(for: .skipIntroEndOffset))
    let duration = player.info.videoDuration?.second ?? marker.end + max(0, offset)
    let target = min(duration, max(effectiveStart(for: marker), marker.end + offset))
    // Record the target immediately so a subsequent backwards seek is recognized even before
    // mpv reports the completed forward seek on the next monitoring tick.
    lastPosition = target
    player.seek(absoluteSecond: target)
    overlay.setShown(false, animated: false)
  }

  private func effectiveStart(for marker: IntroMarker) -> Double {
    let offset = Double(Preference.float(for: .skipIntroStartOffset))
    return min(marker.end, max(0, marker.start + offset))
  }

  func showIdentification(from sender: NSView) {
    guard let duration = player.info.videoDuration?.second else { return }
    let suggested = identity ?? IntroEpisodeIdentity(title: "", season: 1, episode: 1)
    let controller = EpisodeIdentificationViewController(service: service,
                                                         suggestedIdentity: suggested,
                                                         duration: duration)
    controller.completion = { [weak self] identity, marker in
      guard let self else { return }
      self.identificationPopover?.close()
      self.identity = identity
      self.marker = marker
      self.didAutoSkip = false
      self.startMonitoring()
    }

    let popover = NSPopover()
    popover.behavior = .transient
    popover.contentViewController = controller
    identificationPopover = popover
    popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .maxY)
  }
}

private final class SkipIntroOverlayView: NSView {
  var skipAction: (() -> Void)?
  var identifyAction: ((NSView) -> Void)?

  private let skipButton = IntroPrimaryButton(title: NSLocalizedString("skip_intro.button", comment: "Skip Intro"))
  private let identifyButton = NSButton(title: NSLocalizedString("skip_intro.identify", comment: "Identify Episode"),
                                        target: nil,
                                        action: nil)

  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    skipButton.target = self
    skipButton.action = #selector(skipPressed)

    identifyButton.target = self
    identifyButton.action = #selector(identifyPressed)
    identifyButton.font = .systemFont(ofSize: 13, weight: .medium)
    styleAsGlassButton(identifyButton)

    let controls = NSStackView(views: [skipButton, identifyButton])
    controls.orientation = .horizontal
    controls.alignment = .centerY
    controls.spacing = 12
    controls.translatesAutoresizingMaskIntoConstraints = false
    addSubview(controls)
    controls.padding(.all)
    showIdentification()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func showSkip(visible: Bool) {
    skipButton.isHidden = false
    identifyButton.isHidden = true
    setShown(visible, animated: true)
  }

  func showIdentification(message: String? = nil) {
    skipButton.isHidden = true
    identifyButton.isHidden = false
    identifyButton.title = message ?? NSLocalizedString("skip_intro.identify", comment: "Identify Episode")
    setShown(true, animated: true)
  }

  private static let fadeDuration: TimeInterval = 0.25
  private(set) var isShown = false

  /// Fades the overlay in or out. All visibility changes go through here so a fade-out that is
  /// still running never hides the overlay after it has been asked to show again.
  func setShown(_ shown: Bool, animated: Bool) {
    guard shown != isShown else { return }
    isShown = shown
    guard animated, window != nil else {
      alphaValue = shown ? 1 : 0
      isHidden = !shown
      return
    }
    if shown {
      isHidden = false
    }
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = AccessibilityPreferences.adjustedDuration(Self.fadeDuration)
      animator().alphaValue = shown ? 1 : 0
    }, completionHandler: { [weak self] in
      guard let self, !self.isShown else { return }
      self.isHidden = true
    })
  }

  func updateAppearance() {
    skipButton.updateAppearance()
    styleAsGlassButton(identifyButton)
  }

  private func styleAsGlassButton(_ button: NSButton) {
    button.isBordered = true
    if #available(macOS 26.0, *) {
      button.bezelStyle = .glass
    } else {
      button.bezelStyle = .texturedRounded
    }
  }

  @objc private func skipPressed() {
    skipAction?()
  }

  @objc private func identifyPressed() {
    identifyAction?(identifyButton)
  }
}

private final class IntroPrimaryButton: NSButton {
  init(title: String) {
    super.init(frame: .zero)
    self.title = title
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: 36).isActive = true
    widthAnchor.constraint(greaterThanOrEqualToConstant: 112).isActive = true
    updateAppearance()
    setAccessibilityHelp(NSLocalizedString("skip_intro.button_help", comment: "Skip intro button help"))
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func updateAppearance() {
    isBordered = true
    font = .systemFont(ofSize: 14, weight: .semibold)
    contentTintColor = .labelColor
    if #available(macOS 26.0, *) {
      bezelStyle = .glass
    } else {
      bezelStyle = .texturedRounded
    }
  }
}

private final class EpisodeIdentificationViewController: NSViewController, NSSearchFieldDelegate {
  private let service: IntroSkipService
  private let duration: Double
  private let originalCacheKey: String
  private var results: [IntroTitleSearchResult] = []
  private var searchGeneration = 0

  var completion: ((IntroEpisodeIdentity, IntroMarker) -> Void)?

  private let searchField = NSSearchField()
  private let resultsPopup = NSPopUpButton()
  private let seasonField = NSTextField()
  private let episodeField = NSTextField()
  private let statusLabel = NSTextField(labelWithString: "")
  private let findButton = NSButton(title: NSLocalizedString("skip_intro.find", comment: "Find intro"), target: nil, action: nil)

  init(service: IntroSkipService, suggestedIdentity: IntroEpisodeIdentity, duration: Double) {
    self.service = service
    self.duration = duration
    self.originalCacheKey = suggestedIdentity.cacheKey
    super.init(nibName: nil, bundle: nil)
    searchField.stringValue = suggestedIdentity.title
    seasonField.integerValue = suggestedIdentity.season
    episodeField.integerValue = suggestedIdentity.episode
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    view = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 205))

    let title = NSTextField(labelWithString: NSLocalizedString("skip_intro.identify_title", comment: "Identify episode title"))
    title.font = .systemFont(ofSize: 16, weight: .semibold)

    searchField.placeholderString = NSLocalizedString("skip_intro.search_placeholder", comment: "Show name search placeholder")
    searchField.delegate = self

    resultsPopup.removeAllItems()
    resultsPopup.addItem(withTitle: NSLocalizedString("skip_intro.searching", comment: "Searching"))
    resultsPopup.isEnabled = false

    let seasonLabel = NSTextField(labelWithString: NSLocalizedString("skip_intro.season", comment: "Season"))
    let episodeLabel = NSTextField(labelWithString: NSLocalizedString("skip_intro.episode", comment: "Episode"))
    seasonField.alignment = .center
    episodeField.alignment = .center
    seasonField.formatter = positiveIntegerFormatter()
    episodeField.formatter = positiveIntegerFormatter()
    seasonField.widthAnchor.constraint(equalToConstant: 48).isActive = true
    episodeField.widthAnchor.constraint(equalToConstant: 48).isActive = true

    let numberRow = NSStackView(views: [seasonLabel, seasonField, episodeLabel, episodeField])
    numberRow.orientation = .horizontal
    numberRow.alignment = .centerY
    numberRow.spacing = 8

    statusLabel.font = .systemFont(ofSize: 11)
    statusLabel.textColor = .secondaryLabelColor
    statusLabel.lineBreakMode = .byTruncatingTail

    findButton.target = self
    findButton.action = #selector(findIntro)
    findButton.keyEquivalent = "\r"
    findButton.isEnabled = false

    let stack = NSStackView(views: [title, searchField, resultsPopup, numberRow, statusLabel, findButton])
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    searchField.widthAnchor.constraint(equalToConstant: 328).isActive = true
    resultsPopup.widthAnchor.constraint(equalToConstant: 328).isActive = true
    statusLabel.widthAnchor.constraint(equalToConstant: 328).isActive = true
    findButton.alignment = .right
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
      stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -14)
    ])
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    view.window?.makeFirstResponder(searchField)
    search()
  }

  func controlTextDidChange(_ obj: Notification) {
    searchGeneration += 1
    let generation = searchGeneration
    NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(runDebouncedSearch(_:)), object: nil)
    perform(#selector(runDebouncedSearch(_:)), with: generation, afterDelay: 0.3)
  }

  @objc private func runDebouncedSearch(_ generationValue: NSNumber) {
    guard generationValue.intValue == searchGeneration else { return }
    search()
  }

  private func search() {
    let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard query.count >= 2 else {
      updateResults([])
      return
    }
    searchGeneration += 1
    let generation = searchGeneration
    statusLabel.stringValue = NSLocalizedString("skip_intro.searching", comment: "Searching")
    service.searchTitles(query: query) { [weak self] result in
      guard let self, generation == self.searchGeneration else { return }
      switch result {
      case .success(let results):
        self.updateResults(results)
      case .failure:
        self.updateResults([])
        self.statusLabel.stringValue = NSLocalizedString("skip_intro.search_failed", comment: "Search failed")
      }
    }
  }

  private func updateResults(_ results: [IntroTitleSearchResult]) {
    self.results = results
    resultsPopup.removeAllItems()
    if results.isEmpty {
      resultsPopup.addItem(withTitle: NSLocalizedString("skip_intro.no_results", comment: "No results"))
      resultsPopup.isEnabled = false
      findButton.isEnabled = false
      statusLabel.stringValue = NSLocalizedString("skip_intro.no_results", comment: "No results")
    } else {
      resultsPopup.addItems(withTitles: results.map(\.displayName))
      resultsPopup.isEnabled = true
      findButton.isEnabled = true
      statusLabel.stringValue = NSLocalizedString("skip_intro.select_show", comment: "Select show hint")
    }
  }

  @objc private func findIntro() {
    let index = resultsPopup.indexOfSelectedItem
    guard results.indices.contains(index), seasonField.integerValue > 0, episodeField.integerValue > 0 else { return }
    let identity = IntroEpisodeIdentity(title: results[index].name,
                                        season: seasonField.integerValue,
                                        episode: episodeField.integerValue)
    findButton.isEnabled = false
    statusLabel.stringValue = NSLocalizedString("skip_intro.finding", comment: "Finding intro")
    service.resolveManually(title: results[index],
                            identity: identity,
                            originalCacheKey: originalCacheKey,
                            duration: duration) { [weak self] marker in
      guard let self else { return }
      guard let marker else {
        self.findButton.isEnabled = true
        self.statusLabel.stringValue = NSLocalizedString("skip_intro.no_marker", comment: "No intro marker found")
        return
      }
      self.completion?(identity, marker)
    }
  }

  private func positiveIntegerFormatter() -> NumberFormatter {
    let formatter = NumberFormatter()
    formatter.numberStyle = .none
    formatter.minimum = 1
    formatter.maximum = 999
    formatter.allowsFloats = false
    return formatter
  }
}
