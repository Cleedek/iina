//
//  TestSupport.swift
//  iinaTests
//
//  The tests compile the subtitle translation code itself, without the rest of the app, so running them never opens
//  IINA or touches its settings, queue or cache. These are small stand-ins for the parts of the app that code uses.
//

import Cocoa
import Network
import XCTest

// MARK: - App stand-ins

struct Preference {
  struct Key: Hashable {
    let rawValue: String
    static let subLang = Key(rawValue: "subLang")
    static let subTranslateLang = Key(rawValue: "subTranslateLang")
    static let subTranslateEngine = Key(rawValue: "subTranslateEngine")
    static let subTranslateLocalURL = Key(rawValue: "subTranslateLocalURL")
    static let subTranslateModels = Key(rawValue: "subTranslateModels")
    static let subTranslatePlacement = Key(rawValue: "subTranslatePlacement")
    static let subTranslateGoogleHelp = Key(rawValue: "subTranslateGoogleHelp")
    static let subTranslateLocalGoogleHelp = Key(rawValue: "subTranslateLocalGoogleHelp")
    static let subTranslateSaveNextToOriginal = Key(rawValue: "subTranslateSaveNextToOriginal")
  }

  /// The defaults in the app's Preference.swift.
  static let defaults: [Key: Any] = [
    .subTranslateEngine: "google", .subTranslatePlacement: "primary",
    .subTranslateGoogleHelp: true, .subTranslateLocalGoogleHelp: false, .subTranslateSaveNextToOriginal: true,
  ]
  static var values = defaults

  static func string(for key: Key) -> String? { values[key] as? String }
  static func bool(for key: Key) -> Bool { values[key] as? Bool ?? false }
  static func dictionary(for key: Key) -> [String: Any]? { values[key] as? [String: Any] }
  static func set(_ value: Any?, for key: Key) { values[key] = value }
}

enum Utility {
  static let testFolder: URL = {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("iinaTests-\(UUID().uuidString)", isDirectory: true)
    createDirIfNotExist(url: url)
    return url
  }()
  static let cacheURL = testFolder.appendingPathComponent("cache", isDirectory: true)
  static let appSupportDirUrl = testFolder
  static let supportedFileExt: [MPVTrack.TrackType: [String]] = [.video: ["mkv", "mp4"]]

  static func createDirIfNotExist(url: URL) {
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }
}

enum Logger {
  enum Level { case warning, error }
  static func log(_ message: String, level: Level = .warning) {}
}

@objc class FFmpegLogger: NSObject {
  @objc static func debug(_ message: String) {}
  @objc static func error(_ message: String) {}
  @objc static func warn(_ message: String) {}
}

extension Double {
  func prettyFormat() -> String { String(self) }
}

extension Notification.Name {
  static let iinaFileLoaded = Notification.Name("IINAFileLoaded")
}

enum OSDMessage {
  case custom(String)
  case customWithDetail(String, String)
}

/// A player with a list of subtitle tracks and no video.
class PlayerCore: NSObject {
  static let active = PlayerCore()

  class Info {
    struct Time { var second: Double }
    struct State { var active = true }
    var currentURL: URL?
    var subTracks: [MPVTrack] = []
    var sid: Int? = 0
    var secondSid: Int? = 0
    var state = State()
    var videoPosition: Time? = Time(second: 0)
    var subEncoding: String?
    var justOpenedFile = false

    func currentTrack(_ type: MPVTrack.TrackType) -> MPVTrack? {
      let id = type == .sub ? sid : secondSid
      return subTracks.first { $0.id == id }
    }
  }

  class MPV {
    enum Command { case subAdd, subRemove }
    weak var player: PlayerCore?

    func command(_ command: Command, args: [String], checkError: Bool, returnValueCallback: ((Int32) -> Void)? = nil) {
      guard let player else { return }
      switch command {
      case .subAdd:
        // Like mpv, which refuses a subtitle file without subtitles.
        guard let text = try? String(contentsOfFile: args[0], encoding: .utf8), text.contains("-->") else {
          returnValueCallback?(-1)
          return
        }
        let track = MPVTrack(id: (player.info.subTracks.map(\.id).max() ?? 0) + 1, type: .sub, isDefault: false,
                             isForced: false, isSelected: false, isExternal: true)
        track.externalFilename = args[0]
        player.info.subTracks.append(track)
      case .subRemove:
        player.info.subTracks.removeAll { String($0.id) == args[0] }
      }
      returnValueCallback?(0)
    }
  }

  let info = Info()
  let mpv = MPV()
  var messages: [OSDMessage] = []

  override init() {
    super.init()
    mpv.player = self
  }

  func sendOSD(_ message: OSDMessage) { messages.append(message) }
  func setTrack(_ id: Int, forType type: MPVTrack.TrackType) {
    if type == .sub { info.sid = id } else { info.secondSid = id }
  }
  func toggleSubVisibility(_ visible: Bool) {}
  func toggleSecondSubVisibility(_ visible: Bool) {}
  func getTrackInfo() {}
  func getSelectedTracks() {}
  func log(_ message: String, level: Logger.Level) {}
  func openURL(_ url: URL) {}
}

// MARK: - Fake translation services

/// Answers every web request of the tests, so none leaves the Mac.
final class FakeServices: URLProtocol {
  enum Answer {
    /// Every line comes back as "<model> <line>".
    case translate
    /// The service answers without a translation, as when a model refuses the lines.
    case refuse
    case status(Int)
  }

  private static let lock = NSLock()
  private static var _hosts: [String] = []
  private static var _answer: (_ model: String, _ lines: [String]) -> Answer = { _, _ in .translate }

  /// The host of each request made, in order.
  static var hosts: [String] { lock.lock(); defer { lock.unlock() }; return _hosts }
  static var googleWasAsked: Bool { hosts.contains("translate.googleapis.com") }

  static func reset(_ answer: @escaping (_ model: String, _ lines: [String]) -> Answer = { _, _ in .translate }) {
    lock.lock()
    defer { lock.unlock() }
    _hosts = []
    _answer = answer
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    let host = request.url?.host ?? ""
    Self.lock.lock()
    Self._hosts.append(host)
    let answer = Self._answer
    Self.lock.unlock()

    let body = Self.body(of: request)
    var status = 200
    let reply: Any
    if host == "translate.googleapis.com" {
      reply = String(decoding: body, as: UTF8.self).split(separator: "&").map { pair in
        ["Google " + (pair.dropFirst(2).removingPercentEncoding ?? ""), "en"]
      }
    } else {
      let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
      let model = json["model"] as? String ?? ""
      let user = (json["messages"] as? [[String: Any]])?.last?["content"] as? String ?? ""
      let payload = (try? JSONSerialization.jsonObject(with: Data(user.utf8))) as? [String: Any]
      if let lines = payload?["lines"] as? [String: String] {
        switch answer(model, Array(lines.values)) {
        case .translate:
          let translated = lines.mapValues { ["src": $0, "tr": "\(model) \($0)"] }
          let text = String(decoding: try! JSONSerialization.data(withJSONObject: translated), as: UTF8.self)
          reply = ["choices": [["message": ["content": text]]]]
        case .refuse:
          reply = ["choices": [["finish_reason": "content_filter", "message": ["content": NSNull()]] as [String: Any]]]
        case .status(let code):
          status = code
          reply = ["error": "no"]
        }
      } else {
        // The notes on who is who.
        reply = ["choices": [["message": ["content": "PEOPLE: unknown"]]]]
      }
    }
    let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: reply))
    client?.urlProtocolDidFinishLoading(self)
  }

  private static func body(of request: URLRequest) -> Data {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open()
    defer { stream.close() }
    var data = Data(), buffer = [UInt8](repeating: 0, count: 65536)
    while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(buffer, count: count) }
    return data
  }
}

/// Serves one file on this Mac and can hang up early, like a drive that is disconnected while a file is read.
final class OneFileServer {
  private let listener: NWListener
  var address: String { "http://127.0.0.1:\(listener.port!.rawValue)/file.srt" }

  init(_ data: Data, sending count: Int) throws {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    listener = try NWListener(using: parameters)
    let ready = DispatchSemaphore(value: 0)
    listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: \(data.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + data.prefix(count), isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
      }
    }
    listener.start(queue: .global())
    guard ready.wait(timeout: .now() + 5) == .success else { throw CancellationError() }
  }

  deinit { listener.cancel() }
}
