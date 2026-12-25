//
//  ISO639_Helper.swift
//  iina
//
//  Created by lhc on 14/3/2017.
//  Copyright © 2017 lhc. All rights reserved.
//

import Foundation


class ISO639Helper {
  struct Language {
    var code: String
    var name: [String]

    var description: String {
      return "\(name[0]) (\(code))"
    }
  }

  static let descriptionRegex = Regex("^.+?\\(([a-z]{2,3})\\)$")

  static let languages: [Language] = {
    var result: [Language] = []
    for (k, v) in dictionary {
      let names = v.split(separator: ";").map { String($0) }
      result.append(Language(code: k, name: names))
    }
    // Sort by description, ascending alpha order
    result.sort{$0.description.localizedCompare($1.description) == .orderedAscending}
    return result
  }()

  static let dictionary: [String: String] = {
    let filePath = Bundle(for: ISO639Helper.self).path(forResource: "ISO639", ofType: "strings")!
    return NSDictionary(contentsOfFile: filePath) as! [String : String]
  }()

  /// Country codes often used in subtitle file names in place of the language code ("Movie.vn.srt").
  /// None of them is an ISO 639 language code, so mapping them can't hide a real language.
  private static let languageCodeAliases = [
    "vn": "vi", "cz": "cs", "jp": "ja", "cn": "zh", "gr": "el", "ua": "uk", "dk": "da",
  ]

  /// One spelling per language so "vi", "vie" and "vn" all compare equal: the English language name from
  /// ISO639.strings, or the lowercased input when the code is unknown.
  static func canonicalLanguage(_ code: String) -> String {
    let lowercased = code.lowercased()
    let aliased = languageCodeAliases[lowercased] ?? lowercased
    guard let name = dictionary[aliased]?.split(separator: ";").first else { return aliased }
    return name.trimmingCharacters(in: .whitespaces).lowercased()
  }
}
