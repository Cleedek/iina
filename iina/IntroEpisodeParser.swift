//
//  IntroEpisodeParser.swift
//  iina
//
//  Filename parsing kept independent from playback and networking so it can be tested directly.
//

import Foundation

struct IntroEpisodeIdentity: Equatable {
  let title: String
  let season: Int
  let episode: Int

  var cacheKey: String {
    IntroEpisodeParser.normalizedTitle(title)
  }
}

enum IntroEpisodeParser {
  static func isLikelyEpisode(_ url: URL?) -> Bool {
    guard let url else { return false }
    let seasonFolder = try? NSRegularExpression(pattern: #"(?i)^season[\s._-]*\d{1,2}$"#)
    if url.pathComponents.contains(where: { component in
      guard let seasonFolder else { return false }
      return seasonFolder.firstMatch(in: component, range: NSRange(component.startIndex..., in: component)) != nil
    }) {
      return true
    }

    let filename = url.deletingPathExtension().lastPathComponent
    let episodeHint = try? NSRegularExpression(pattern: #"(?i)(?:^|[\s._\-\[])e(?:p(?:isode)?)?[\s._-]*\d{1,3}(?:\D|$)"#)
    return episodeHint?.firstMatch(in: filename, range: NSRange(filename.startIndex..., in: filename)) != nil
  }

  static func normalizedTitle(_ title: String) -> String {
    title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
      .lowercased()
  }

  static func episodeIdentity(from url: URL?) -> IntroEpisodeIdentity? {
    guard let url else { return nil }
    let filename = url.deletingPathExtension().lastPathComponent
    let patterns = [
      #"(?i)(?:^|[\s._\-\[])[s](\d{1,2})[\s._\-]*[e](\d{1,3})(?:\D|$)"#,
      #"(?i)(?:^|[\s._\-\[])(\d{1,2})[x](\d{1,3})(?:\D|$)"#,
      #"(?i)(?:^|[\s._\-\[])season[\s._\-]*(\d{1,2}).*?episode[\s._\-]*(\d{1,3})(?:\D|$)"#
    ]

    for pattern in patterns {
      guard let expression = try? NSRegularExpression(pattern: pattern),
            let match = expression.firstMatch(in: filename, range: NSRange(filename.startIndex..., in: filename)),
            let seasonRange = Range(match.range(at: 1), in: filename),
            let episodeRange = Range(match.range(at: 2), in: filename),
            let season = Int(filename[seasonRange]),
            let episode = Int(filename[episodeRange]) else { continue }

      let matchStart = Range(match.range, in: filename)?.lowerBound ?? filename.startIndex
      var title = cleanFilenameTitle(String(filename[..<matchStart]))
      if title.isEmpty {
        let parent = url.deletingLastPathComponent().lastPathComponent
        title = cleanFilenameTitle(parent.replacingOccurrences(of: #"(?i)^season[\s._-]*\d+$"#,
                                                                with: "",
                                                                options: .regularExpression))
        if title.isEmpty {
          title = cleanFilenameTitle(url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent)
        }
      }
      guard !title.isEmpty else { return nil }
      return IntroEpisodeIdentity(title: title, season: season, episode: episode)
    }
    return nil
  }

  private static func cleanFilenameTitle(_ value: String) -> String {
    value
      .replacingOccurrences(of: #"\[[^\]]*\]|\([^\)]*\)$"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"[._]+"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-")))
  }
}
