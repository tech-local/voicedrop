import Foundation
import NaturalLanguage

// Put the useful part first for clipboard managers. The unchanged VoiceDrop suffix
// keeps old recordings sortable and prevents two similar notes colliding.
enum ClipTitle {
  static let separator = " — "
  static var enabled: Bool { !UserDefaults.standard.bool(forKey: "privateFilenames") }

  struct Name {
    let title: String?
    let id: String
    var date: Date? { Clips.stamp.date(from: String(id.dropFirst(10).prefix(17))) }
    init?(_ url: URL) {
      let pieces = url.deletingPathExtension().lastPathComponent.components(separatedBy: separator)
      guard pieces.count <= 2, let id = pieces.last, id.utf8.count == 36,
        id.range(
          of: #"^VoiceDrop-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-[A-F0-9]{8}$"#,
          options: .regularExpression) != nil
      else { return nil }
      let title = pieces.count == 2 ? pieces[0] : nil
      if let title {
        guard !title.isEmpty, title.utf8.count <= 180,
          title.range(of: #"^[\p{L}\p{N}][\p{L}\p{M}\p{N} .’'-]*$"#, options: .regularExpression)
            != nil
        else { return nil }
      }
      self.title = title
      self.id = id
    }
  }

  // Name a fresh recording exactly once, before a sidecar or clipboard URL exists.
  // A failed move keeps the original usable. Never change yesterday's file URLs.
  static func apply(_ raw: String?, to url: URL) -> URL {
    guard let raw, let title = clean(raw), url.pathExtension == "m4a",
      let name = Name(url), name.title == nil, Clips.readable(url)
    else { return url }
    let target = url.deletingLastPathComponent().appendingPathComponent(
      title + separator + url.lastPathComponent)
    for path in [url, target] {
      let sidecar = path.deletingPathExtension().appendingPathExtension("txt")
      guard (try? FileManager.default.attributesOfItem(atPath: sidecar.path)) == nil else {
        return url
      }
    }
    do {
      try FileManager.default.moveItem(at: url, to: target)
      return target
    } catch { return url }
  }

  // Reject obvious secrets, personal identifiers and links. This is a heuristic,
  // not a redaction service. Private filenames can be selected in the menu.
  static func suitable(_ words: String) -> Bool {
    words.range(
      of:
        #"(?i)(@|https?://|www\.|\b(?:password|passcode|secret|otp|pin|api[ -]?key|token|credentials?|verification code|card number|security code)\b|(?:\d[ .-]*){4,}|[\p{Latin}\p{N}_-]{26,})"#,
      options: .regularExpression) == nil
  }

  private static func words(in text: String) -> [String] {
    let safe =
      text
      .replacingOccurrences(of: #"[\uFE00-\uFE0F]"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"[^\p{L}\p{M}\p{N}’'.-]+"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"(?<!\d)\.|\.(?!\d)"#, with: " ", options: .regularExpression)
    return safe.split(separator: " ").compactMap {
      let word = $0.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
      guard let first = word.first, first.isLetter || first.isNumber else { return nil }
      return word
    }
  }

  static func clean(_ raw: String) -> String? {
    let text = String(raw.prefix(256)).precomposedStringWithCanonicalMapping
    guard suitable(text) else { return nil }
    var result = ""
    for word in words(in: text) {
      let candidate = result.isEmpty ? word : result + " " + word
      if candidate.utf8.count > 112 || candidate.count > 62 { break }
      result = candidate
    }
    guard result.contains(where: \.isLetter) else { return nil }
    return result.prefix(1).uppercased() + result.dropFirst()
  }

  static func languageName(_ locale: Locale) -> String {
    let code = locale.language.languageCode?.identifier ?? "en"
    return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code
  }

  // Short titles, names and acronyms are poor language samples. A script
  // mismatch is reliable even when there's too little text to classify.
  private static func fits(_ name: String, _ locale: Locale) -> Bool {
    locale.language.script?.identifier != "Latn"
      || name.range(of: #"[\p{L}&&[^\p{Latin}]]"#, options: .regularExpression) == nil
  }

  // Run statistical language detection only on the background generation task.
  static func generated(_ response: String, locale: Locale) -> String? {
    guard let name = clean(response), (2...7).contains(name.split(separator: " ").count),
      fits(name, locale)
    else { return nil }
    let detector = NLLanguageRecognizer()
    detector.processString(name)
    if let best = detector.languageHypotheses(withMaximum: 1).first, best.value > 0.85,
      let expected = locale.language.languageCode,
      Locale(identifier: best.key.rawValue).language.languageCode != expected
    {
      return nil
    }
    return name
  }

  static func topic(
    generated: String?, transcript: String?, heard: String = "", locale: Locale = .current
  ) -> String? {
    guard suitable(heard), transcript.map({ suitable(String($0.prefix(1500))) }) ?? true else {
      return nil
    }
    if let generated, fits(generated, locale) { return generated }
    if let phrase = transcript.flatMap(extract), fits(phrase, locale) { return phrase }
    if !heard.isEmpty, let phrase = extract(heard), fits(phrase, locale) { return phrase }
    return nil
  }

  // Fast extractive fallback for short notes, older systems and offline model failures.
  // Prefer a compact, information-rich phrase over a conversational introduction.
  static func extract(_ raw: String) -> String? {
    let text = String(raw.prefix(1500))
    guard suitable(text) else { return nil }
    let omit: Set<String> = [
      "a", "an", "the", "to", "at", "of", "in", "my", "his", "her", "it", "and", "is", "was", "up",
      "for", "into", "from", "with", "on", "about", "some", "its", "this", "that", "you", "me",
      "just", "can", "could", "please", "would", "should", "i", "i’m", "i'd", "i’ve", "i'll", "i'm",
      "we", "they", "like", "want", "need", "going", "think", "maybe", "very", "wondering", "well",
      "so", "um", "uh", "oh", "okay", "ok", "hey", "hi", "yeah", "thanks", "let", "really", "your",
      "do", "make", "get", "give", "go", "have", "also", "there", "be", "then", "know", "if", "how",
      "when", "what", "more", "as", "thing", "something", "sort", "quite", "love", "able", "see",
    ]
    var best = (score: 0, phrase: "")
    let clauses = text.replacingOccurrences(
      of: #"[.!?;:,\n]+(?!\d)"#, with: "\n", options: .regularExpression)
    for (line, clause) in clauses.split(separator: "\n").prefix(12).enumerated() {
      let words = words(in: String(clause))
      for i in words.indices where !omit.contains(words[i].lowercased()) {
        var score = 0
        for j in i..<min(words.count, i + 6) {
          if omit.contains(words[j].lowercased()) {
            score -= 2
            continue
          }
          score +=
            4 + min(words[j].count, 10)
            + (words[j].dropFirst().contains(where: \.isUppercase) ? 5 : 0)
          if score - line * 3 > best.score {
            best = (score - line * 3, words[i...j].joined(separator: " "))
          }
        }
      }
    }
    return clean(best.phrase)
  }
}
