import Foundation

// Spelling hints in a plain file. A person or an agent can add a term the model got wrong.
struct Vocabulary {
  static let limit = 100
  static let budget = 1000
  static let starter = """
    # VoiceDrop dictionary. One correctly spelled name or term per line.
    # The newest 100 terms are sent as spelling hints when transcription is on.
    ChatGPT
    Codex
    Claude
    VoiceDrop

    """
  static let local = Vocabulary(
    file: Clips.local.folder.deletingLastPathComponent().appendingPathComponent("Dictionary.txt"))
  let file: URL

  func prepare() throws {
    guard !FileManager.default.fileExists(atPath: file.path) else { return }
    try Data(Self.starter.utf8).write(to: file, options: .withoutOverwriting)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
  }

  // Read before each recording, so an added term applies to the next one.
  func terms() -> [String] {
    guard Clips.readable(file),
      let size = try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int,
      size <= 256 * 1024, let text = try? String(contentsOf: file, encoding: .utf8)
    else { return [] }
    return Self.parse(text)
  }

  // Other apps can write this file. Accept short terms only. The last spelling of a term wins.
  static func parse(_ text: String) -> [String] {
    let unsupported = CharacterSet(charactersIn: "<>{}[]\\").union(.controlCharacters)
    var seen = Set<String>()
    var kept: [String] = []
    var used = 0
    for line in text.components(separatedBy: .newlines).reversed() {
      let term = line.trimmingCharacters(in: .whitespaces)
      guard !term.isEmpty, !term.hasPrefix("#"), term.count <= 50,
        term.split(separator: " ").count <= 5,
        term.rangeOfCharacter(from: unsupported) == nil, !seen.contains(term.lowercased())
      else { continue }
      guard kept.count < limit, used + term.count <= budget else { break }
      seen.insert(term.lowercased())
      used += term.count
      kept.append(term)
    }
    return kept.reversed()
  }
}
