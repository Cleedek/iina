//
//  SubtitleTranslationTests.swift
//  iinaTests
//

import XCTest

@MainActor
final class SubtitleTranslationTests: XCTestCase {

  private let queue = TranslationQueue.shared
  private var folder: URL!

  override func setUp() async throws {
    URLProtocol.registerClass(FakeServices.self)
    FakeServices.reset()
    Preference.values = Preference.defaults
    Preference.set("cs", for: .subTranslateLang)
    useLocalModel("first")
    folder = Utility.testFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
    Utility.createDirIfNotExist(url: folder)
  }

  override func tearDown() async throws {
    queue.jobs.forEach { queue.remove($0.id) }
    URLProtocol.unregisterClass(FakeServices.self)
  }

  // MARK: - Helpers

  private func useLocalModel(_ model: String) {
    TranslationEngine.current = .local
    TranslationEngine.local.model = model
  }

  private func srt(_ lines: [String]) -> String {
    lines.enumerated().map { i, line in
      String(format: "%d\n00:%02d:%02d,000 --> 00:%02d:%02d,900\n%@\n", i + 1, i / 60, i % 60, i / 60, i % 60, line)
    }.joined(separator: "\n")
  }

  private func numbered(_ count: Int) -> [String] { (1...count).map { "Number \($0) here" } }

  @discardableResult
  private func write(_ text: String, _ name: String, encoding: String.Encoding = .utf8) throws -> URL {
    let url = folder.appendingPathComponent(name)
    try text.data(using: encoding)!.write(to: url)
    return url
  }

  private func wait(_ what: String, until condition: () -> Bool) async throws {
    for _ in 0..<500 {
      if condition() { return }
      try await Task.sleep(nanoseconds: 20_000_000)
    }
    XCTFail("Waited too long: \(what)")
    throw CancellationError()
  }

  /// Adds the file and waits until the queue is done with it.
  private func translate(_ url: URL) async throws -> TranslationJob {
    queue.clearFinished()
    queue.add(urls: [url])
    return try await settled()
  }

  private func settled() async throws -> TranslationJob {
    try await wait("the job to finish") { [.done, .error].contains(queue.jobs.first?.status) }
    return queue.jobs[0]
  }

  private func texts(_ job: TranslationJob) throws -> [String] {
    try SubtitleTranslator.readCues(file: XCTUnwrap(job.outputPath), ordinal: 0, external: true, encoding: nil).map(\.text)
  }

  /// Translates over a playing video and returns what the player shows at the end.
  private func translateLive(_ lines: [String]) async throws -> [String] {
    let player = PlayerCore()
    let subtitle = try write(srt(lines), "Movie.en.srt")
    let track = MPVTrack(id: 1, type: .sub, isDefault: true, isForced: false, isSelected: true, isExternal: true)
    track.externalFilename = subtitle.path
    player.info.subTracks = [track]
    player.info.sid = 1
    player.info.currentURL = folder.appendingPathComponent("Movie.mkv")
    SubtitleTranslator.translate(player: player, to: "cs")
    try await wait("the live translation to finish") { queue.jobs.isEmpty }
    let shown = try XCTUnwrap(player.info.currentTrack(.sub)?.externalFilename)
    return try SubtitleTranslator.readCues(file: shown, ordinal: 0, external: true, encoding: nil).map(\.text)
  }

  // MARK: - 1. A local model keeps the subtitles on this Mac

  func testLocalModelDoesNotSendSubtitlesToGoogle() async throws {
    let shown = try await translateLive(numbered(40))
    XCTAssertEqual(shown, numbered(40).map { "first " + $0 })
    XCTAssertFalse(FakeServices.googleWasAsked)
    XCTAssertEqual(Set(FakeServices.hosts), ["localhost"])
  }

  func testLocalModelLeavesLinesOutWithoutAskingGoogle() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .refuse : .translate }
    _ = try await translate(write(srt(numbered(60)), "Movie.srt"))
    XCTAssertFalse(FakeServices.googleWasAsked)
  }

  func testGoogleHelpsALocalModelOnlyWhenSwitchedOn() async throws {
    TranslationEngine.local.googleHelps = true
    _ = try await translateLive(numbered(40))
    XCTAssertTrue(FakeServices.googleWasAsked)
  }

  func testGoogleHelpIsSeparateForLocalAndCloudModels() {
    XCTAssertFalse(TranslationEngine.local.googleHelps)
    XCTAssertTrue(TranslationEngine.gemini.googleHelps)
    TranslationEngine.gemini.googleHelps = false
    TranslationEngine.local.googleHelps = true
    XCTAssertFalse(TranslationEngine.anthropic.googleHelps)
    XCTAssertTrue(TranslationEngine.local.googleHelps)
    XCTAssertFalse(TranslationEngine.local.help.contains("private"))
  }

  // MARK: - 2. A refused section doesn't stop the file

  func testRefusedSectionIsLeftInTheOriginalAndTheRestIsTranslated() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .refuse : .translate }
    let job = try await translate(write(srt(numbered(90)), "Movie.srt"))
    XCTAssertEqual(job.status, .done, job.error)
    XCTAssertEqual(job.untranslated, 30)
    XCTAssertTrue(TranslationQueue.note(for: job, paused: false).contains("30 not translated"))
    let expected = (1...90).map { (31...60).contains($0) ? "Number \($0) here" : "first Number \($0) here" }
    XCTAssertEqual(try texts(job), expected)
  }

  func testRefusedFirstSectionStillShowsTheRestOverTheVideo() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 1 here") ? .refuse : .translate }
    let shown = try await translateLive(numbered(90))
    XCTAssertEqual(shown, (1...90).map { $0 <= 30 ? "Number \($0) here" : "first Number \($0) here" })
  }

  func testGoogleFillsARefusedSectionWhenItMayHelp() async throws {
    TranslationEngine.local.googleHelps = true
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .refuse : .translate }
    let job = try await translate(write(srt(numbered(60)), "Movie.srt"))
    XCTAssertEqual(job.untranslated, 0)
    XCTAssertEqual(try texts(job)[30], "Google Number 31 here")
  }

  func testModelThatNeverAnswersIsAnErrorAndCanBeTriedAgain() async throws {
    FakeServices.reset { _, _ in .refuse }
    var job = try await translate(write(srt(numbered(300)), "Movie.srt"))
    XCTAssertEqual(job.status, .error)
    XCTAssertLessThan(FakeServices.hosts.count, 10, "It should give up after a few sections, not ask for all ten")

    FakeServices.reset()
    queue.retry(job.id)
    job = try await settled()
    XCTAssertEqual(job.status, .done, job.error)
    XCTAssertEqual(try texts(job), numbered(300).map { "first " + $0 })
  }

  // MARK: - 3. A replaced subtitle file is translated anew

  func testReplacedSubtitlesAreNotServedFromTheCache() async throws {
    let url = try write(srt(["Old text"]), "Movie.srt")
    var job = try await translate(url)
    XCTAssertEqual(try texts(job), ["first Old text"])

    FakeServices.reset()
    job = try await translate(url)
    XCTAssertEqual(try texts(job), ["first Old text"])
    XCTAssertEqual(FakeServices.hosts, [], "Unchanged subtitles come from the cache")

    try write(srt(["New text"]), "Movie.srt")
    job = try await translate(url)
    XCTAssertEqual(try texts(job), ["first New text"])
  }

  func testAddingAChangedFileReplacesTheOneWaiting() async throws {
    queue.setPaused(true)
    defer { queue.setPaused(false) }
    let url = try write(srt(["Old text"]), "Movie.srt")
    queue.add(urls: [url])
    try await wait("the file to be added") { queue.jobs.count == 1 }
    try write(srt(["New text"]), "Movie.srt")
    queue.add(urls: [url])
    try await wait("the new text") { queue.jobs.first?.cues.first?.text == "New text" }
    XCTAssertEqual(queue.jobs.count, 1)
  }

  // MARK: - 4. Text encodings

  func testReadsSubtitlesInDifferentEncodings() throws {
    let czech = ["Příliš žluťoučký kůň", "Druhý řádek"]
    let ass = """
      [Script Info]
      ScriptType: v4.00+

      [Events]
      Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
      Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,\(czech[0])
      Dialogue: 0,0:00:03.00,0:00:04.00,Default,,0,0,0,,\(czech[1])

      """
    let bom = "\u{FEFF}"
    let files = [
      try write(srt(czech), "utf8.srt"),
      try write(srt(czech), "windows.srt", encoding: .windowsCP1250),
      try write(bom + srt(czech), "utf16le.srt", encoding: .utf16LittleEndian),
      try write(bom + srt(czech), "utf16be.srt", encoding: .utf16BigEndian),
      try write(bom + ass, "utf16le.ass", encoding: .utf16LittleEndian),
    ]
    for file in files {
      let cues = try SubtitleTranslator.readCues(file: file.path, ordinal: 0, external: true, encoding: nil)
      XCTAssertEqual(cues.map(\.text), czech, file.lastPathComponent)
    }
  }

  // MARK: - 5. Language codes of different kinds

  func testLanguageCodesOfDifferentKindsAreTheSameLanguage() {
    for (short, others) in ["vi": ["vie", "VIE", "vn"], "cs": ["cze", "ces", "cz"], "en": ["eng"], "de": ["ger", "deu"]] {
      for other in others {
        XCTAssertEqual(ISO639Helper.canonicalLanguage(short), ISO639Helper.canonicalLanguage(other), "\(short) and \(other)")
      }
    }
    XCTAssertNotEqual(ISO639Helper.canonicalLanguage("cs"), ISO639Helper.canonicalLanguage("sk"))
    XCTAssertEqual(ISO639Helper.canonicalLanguage("qqq"), "qqq")
  }

  func testQueuePicksTheSubtitleFileInThePreferredLanguage() async throws {
    try write(srt(["English"]), "Movie.eng.srt")
    try write(srt(["Vietnamese"]), "Movie.vie.srt")
    let video = try write("", "Movie.mkv")
    for (preferred, expected) in [("vi,cs,en", "Vietnamese"), ("en,cs,vi", "English")] {
      Preference.set(preferred, for: .subLang)
      let job = try await translate(video)
      XCTAssertEqual(job.cues.map(\.text), [expected])
    }
  }

  // MARK: - 6. One file never mixes two translators

  func testChangingTheModelStartsTheFileOver() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .status(401) : .translate }
    var job = try await translate(write(srt(numbered(60)), "Movie.srt"))
    XCTAssertEqual(job.status, .error)
    XCTAssertEqual(job.linesDone, 30)

    FakeServices.reset()
    useLocalModel("second")
    queue.retry(job.id)
    job = try await settled()
    XCTAssertEqual(try texts(job), numbered(60).map { "second " + $0 })
  }

  func testChangingToGoogleStartsTheFileOver() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .status(401) : .translate }
    var job = try await translate(write(srt(numbered(60)), "Movie.srt"))
    FakeServices.reset()
    TranslationEngine.current = .google
    queue.retry(job.id)
    job = try await settled()
    XCTAssertEqual(try texts(job), numbered(60).map { "Google " + $0 })
  }

  func testTheSameModelCarriesOnWhereItWas() async throws {
    FakeServices.reset { _, lines in lines.contains("Number 31 here") ? .status(401) : .translate }
    var job = try await translate(write(srt(numbered(60)), "Movie.srt"))
    FakeServices.reset()
    queue.retry(job.id)
    job = try await settled()
    XCTAssertEqual(try texts(job), numbered(60).map { "first " + $0 })
    XCTAssertEqual(FakeServices.hosts.count, 1, "Only the second section is asked for")
  }

  // MARK: - Smaller bugs

  func testSidecarNamesKeepTheWholeVideoName() {
    let names = ["Dr.No.mkv": "Dr.No.cs.translated.srt", "Movie.mkv": "Movie.cs.translated.srt",
                 "Movie.en.srt": "Movie.cs.translated.srt", "Dr.No.en.srt": "Dr.No.cs.translated.srt"]
    for (original, expected) in names {
      let url = folder.appendingPathComponent(original)
      XCTAssertEqual(TranslationQueue.sidecarURL(for: url, lang: "cs").lastPathComponent, expected)
    }
  }

  func testRetryDelayAcceptsAnyHeader() {
    let delays: [String?: Double] = [nil: 20, "5": 5, "0": 0, "3600": 60, "-1": 20, "nan": 20, "inf": 60, "-inf": 20,
                                     "Wed, 21 Oct 2026 07:28:00 GMT": 20]
    for (header, expected) in delays {
      XCTAssertEqual(LanguageModelClient.retryDelay(header), expected, header ?? "no header")
    }
  }

  func testDrawnShapesAreNotText() {
    let clean = { (text: String) in SubtitleTranslator.cleanAss("0,0,Default,,0,0,0,," + text) }
    XCTAssertEqual(clean(#"{\p1}m 0 0 l 100 0 100 50{\p0}"#), "")
    XCTAssertEqual(clean(#"{\an7\pos(10,20)\p4\c&HFFFFFF&}m 0 0 l 100 0"#), "")
    XCTAssertEqual(clean(#"{\p1}m 0 0{\c&H00&} l 1 1{\p0}Shop sign"#), "Shop sign")
    XCTAssertEqual(clean(#"Before {\p1}m 0 0 l 5 5{\p0}after"#), "Before after")
    XCTAssertEqual(clean(#"{\pos(10,20)}Hello {\i1}there{\i0}"#), "Hello <i>there</i>")
  }

  func testAFileThatCannotBeReadToTheEndIsAnError() throws {
    let text = Data(srt(numbered(50)).utf8)
    let whole = try OneFileServer(text, sending: text.count)
    let cues = try FFmpegController.readTextSubtitles(fromFile: whole.address, streamOrdinal: 0, charEncoding: nil, subtractStartTime: false)
    XCTAssertEqual(cues.count, 50)
    let half = try OneFileServer(text, sending: text.count / 2)
    XCTAssertThrowsError(try FFmpegController.readTextSubtitles(fromFile: half.address, streamOrdinal: 0, charEncoding: nil, subtractStartTime: false)) {
      XCTAssertTrue($0.localizedDescription.contains("read to the end"), $0.localizedDescription)
    }
  }

  func testAnswersThatWereCutOffAreNotUsed() throws {
    let claude: (String) -> [String: Any] = { ["stop_reason": $0, "content": [["type": "thinking", "thinking": "Hm"], ["type": "text", "text": "Hi"]]] }
    XCTAssertEqual(try LanguageModelClient.answer(in: claude("end_turn"), from: .anthropic), "Hi")
    XCTAssertThrowsError(try LanguageModelClient.answer(in: claude("max_tokens"), from: .anthropic))
    let openAI: (String) -> [String: Any] = { ["choices": [["finish_reason": $0, "message": ["content": "Hi"]] as [String: Any]]] }
    XCTAssertEqual(try LanguageModelClient.answer(in: openAI("stop"), from: .openai), "Hi")
    XCTAssertThrowsError(try LanguageModelClient.answer(in: openAI("length"), from: .openai)) {
      XCTAssertTrue(($0 as? TranslationServiceError)?.isUnusableAnswer == true)
    }
  }

  func testUnfinishedWorkIsFoundAtLaunch() throws {
    let job = TranslationJob(id: UUID(), name: "Movie", sourceKey: "key", lang: "cs")
    func saved(_ status: String, paused: Bool) throws -> URL {
      var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(job)) as? [String: Any])
      json["status"] = status
      let url = folder.appendingPathComponent("queue.json")
      try JSONSerialization.data(withJSONObject: ["jobs": [json], "paused": paused]).write(to: url)
      return url
    }
    XCTAssertTrue(TranslationQueue.hasUnfinishedWork(in: try saved("waiting", paused: false)))
    XCTAssertTrue(TranslationQueue.hasUnfinishedWork(in: try saved("running", paused: false)))
    XCTAssertFalse(TranslationQueue.hasUnfinishedWork(in: try saved("waiting", paused: true)))
    XCTAssertFalse(TranslationQueue.hasUnfinishedWork(in: try saved("done", paused: false)))
    XCTAssertFalse(TranslationQueue.hasUnfinishedWork(in: try saved("error", paused: false)))
    XCTAssertFalse(TranslationQueue.hasUnfinishedWork(in: folder.appendingPathComponent("missing.json")))
  }

  func testAQueueSavedByAnOlderVersionStillLoads() throws {
    let job = TranslationJob(id: UUID(), name: "Movie", sourceKey: "key", lang: "cs")
    var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(job)) as? [String: Any])
    json["engine"] = nil
    json["untranslated"] = nil
    let loaded = try JSONDecoder().decode(TranslationJob.self, from: JSONSerialization.data(withJSONObject: json))
    XCTAssertEqual(loaded, job)
  }
}
