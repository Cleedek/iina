//
//  IntroCustomTimingStore.swift
//  iina
//

import Foundation

struct IntroCustomTiming: Equatable {
  let title: String
  let start: Double
  let end: Double
  let isEnabled: Bool

  init(title: String, start: Double, end: Double, isEnabled: Bool = true) {
    self.title = title
    self.start = start
    self.end = end
    self.isEnabled = isEnabled
  }
}

enum IntroCustomTimingStore {
  private static let titleKey = "title"
  private static let startKey = "start"
  private static let endKey = "end"
  private static let enabledKey = "enabled"

  static func suggestedSeriesTitle(for url: URL?) -> String {
    if let identity = IntroEpisodeParser.episodeIdentity(from: url) {
      return identity.title
    }
    guard let url else { return "" }
    let parent = url.deletingLastPathComponent().lastPathComponent
    if isSeasonFolder(parent) {
      return url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
    }
    return parent
  }

  static func timing(for url: URL?) -> IntroCustomTiming? {
    guard let timing = storedTiming(for: url), timing.isEnabled else { return nil }
    return timing
  }

  static func storedTiming(for url: URL?) -> IntroCustomTiming? {
    guard let key = seriesKey(for: url),
          let value = allTimings()[key] as? [String: Any],
          let title = value[titleKey] as? String,
          let start = value[startKey] as? NSNumber,
          let end = value[endKey] as? NSNumber else { return nil }
    return IntroCustomTiming(title: title,
                             start: start.doubleValue,
                             end: end.doubleValue,
                             isEnabled: (value[enabledKey] as? NSNumber)?.boolValue ?? true)
  }

  static func save(_ timing: IntroCustomTiming, for url: URL?) {
    guard let key = seriesKey(for: url) else { return }
    var timings = allTimings()
    let value: [String: Any] = [titleKey: timing.title,
                                startKey: timing.start,
                                endKey: timing.end,
                                enabledKey: timing.isEnabled]
    timings[key] = value
    let titleAlias = IntroEpisodeParser.normalizedTitle(timing.title)
    if !titleAlias.isEmpty {
      timings[titleAlias] = value
    }
    Preference.set(timings, for: .skipIntroCustomTimings)
  }

  static func setEnabled(_ isEnabled: Bool, for url: URL?) {
    guard let timing = storedTiming(for: url) else { return }
    save(IntroCustomTiming(title: timing.title,
                           start: timing.start,
                           end: timing.end,
                           isEnabled: isEnabled),
         for: url)
  }

  static func remove(for url: URL?) {
    guard let key = seriesKey(for: url) else { return }
    var timings = allTimings()
    if let value = timings[key] as? [String: Any], let title = value[titleKey] as? String {
      timings.removeValue(forKey: IntroEpisodeParser.normalizedTitle(title))
    }
    timings.removeValue(forKey: key)
    Preference.set(timings, for: .skipIntroCustomTimings)
  }

  static func seriesKey(for url: URL?) -> String? {
    let title = suggestedSeriesTitle(for: url)
    let key = IntroEpisodeParser.normalizedTitle(title)
    return key.isEmpty ? nil : key
  }

  static func parseTime(_ value: String) -> Double? {
    let parts = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
    guard (1...3).contains(parts.count), parts.allSatisfy({ Double($0) != nil }) else { return nil }
    let values = parts.compactMap { Double($0) }
    guard values.count == parts.count, values.allSatisfy({ $0 >= 0 }) else { return nil }
    switch values.count {
    case 1:
      return values[0]
    case 2:
      guard values[1] < 60 else { return nil }
      return values[0] * 60 + values[1]
    case 3:
      guard values[1] < 60, values[2] < 60 else { return nil }
      return values[0] * 3600 + values[1] * 60 + values[2]
    default:
      return nil
    }
  }

  static func formatTime(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded()))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let remainingSeconds = total % 60
    if hours > 0 {
      return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
    }
    return String(format: "%02d:%02d", minutes, remainingSeconds)
  }

  private static func allTimings() -> [String: Any] {
    Preference.dictionary(for: .skipIntroCustomTimings) ?? [:]
  }

  private static func isSeasonFolder(_ value: String) -> Bool {
    let normalized = IntroEpisodeParser.normalizedTitle(value)
    let parts = normalized.split(separator: " ")
    return parts.count == 2 && parts[0] == "season" && Int(parts[1]) != nil
  }
}
