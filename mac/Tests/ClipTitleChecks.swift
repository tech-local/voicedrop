import AppKit

func checkClipTitles(in temp: URL) throws {
  let fm = FileManager.default
  let folder = temp.appendingPathComponent("Titles")
  let clips = Clips(folder: folder)
  try clips.prepare()
  let old = folder.appendingPathComponent("VoiceDrop-2026-12-03-080100-ACCD2000.m4a")
  let fresh = folder.appendingPathComponent("VoiceDrop-2026-12-04-090200-ACCD2100.m4a")
  for file in [old, fresh] { try Data("sample".utf8).write(to: file) }
  let named = ClipTitle.apply("Clipboard history search", to: fresh)
  precondition(
    named.lastPathComponent == "Clipboard history search — VoiceDrop-2026-12-04-090200-ACCD2100.m4a"
  )
  precondition(!fm.fileExists(atPath: fresh.path) && Clips.readable(named))
  precondition(ClipTitle.apply("Changed title", to: named) == named)
  precondition(
    clips.files().map(\.lastPathComponent) == [named.lastPathComponent, old.lastPathComponent])
  let note = SavedNote(clip: named)
  let sidecar = try note.save(Transcript(text: "Add search to clipboard history.", model: "stub"))
  precondition(note.files == [named, sidecar] && note.text == "Add search to clipboard history.")
  precondition(
    note.title(note.text).hasSuffix("Clipboard history search") && note.day != "Recordings")
  let outside = folder.appendingPathComponent("Unrelated meeting.m4a")
  try Data().write(to: outside)
  precondition(ClipTitle.apply("Test", to: outside) == outside)
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  precondition(Paste.copy(note.files, board: board) != nil)
  precondition(board.pasteboardItems?.count == 2)
  for item in board.pasteboardItems ?? [] {
    precondition(
      !item.types.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")))
  }
  precondition(Paste.copy(text: "Test", board: board) != nil)
  precondition(
    board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.TransientType")) == false)
  var pruned: Set<String> = []
  clips.prune(now: Date().addingTimeInterval(31 * 86400)) { pruned.insert($0.lastPathComponent) }
  precondition(pruned == Set([old, named, sidecar].map(\.lastPathComponent)))
  let taken = folder.appendingPathComponent("Collision — " + old.lastPathComponent)
  try Data("keep".utf8).write(to: taken.deletingPathExtension().appendingPathExtension("txt"))
  precondition(ClipTitle.apply("Collision", to: old) == old)
  try Data("original".utf8).write(to: taken)
  precondition(ClipTitle.apply("Collision", to: old) == old && Clips.readable(old))
  let persisted = try Data(contentsOf: taken)
  precondition(persisted == Data("original".utf8))
  let subject = ClipTitle.extract(
    "Um, so can you please add search to my clipboard history? I would love to see my earlier recordings."
  )
  precondition(subject?.lowercased().contains("clipboard history") == true)
  let ramble =
    "So what I want you to do is I want you to think about how we can add search to the clipboard history"
  precondition(ClipTitle.extract(ramble)?.lowercased().contains("clipboard history") == true)
  precondition(ClipTitle.extract("Um so please could you ... uh") == nil)
  for sample in [
    "alice@example.org", "the password is abc123", "OTP 483910", "https://example.org/account",
    "API key foobar", "4111 1111 1111 1111",
  ] {
    precondition(ClipTitle.clean(sample) == nil && ClipTitle.extract(sample) == nil)
  }
  let clean = ClipTitle.clean("../../\n Café: design / Prototype 🎙️\u{202E}..")
  precondition(clean == "Café design Prototype")
  let long = ClipTitle.clean(String(repeating: "開發者", count: 40))
  precondition((long?.utf8.count ?? 0) <= 112)
  precondition(ClipTitle.clean("Crème brûlée ideas") == "Crème brûlée ideas")
  precondition(ClipTitle.clean("GPT-6.3 Astra support") == "GPT-6.3 Astra support")
  let english = Locale(identifier: "en_ZA")
  let japanese = Locale(identifier: "ja_JP")
  let foreign = "音声メモ テスト"
  let local = "We should improve clipboard history search"
  precondition(ClipTitle.languageName(english) == "English")
  precondition(ClipTitle.generated(foreign, locale: english) == nil)
  precondition(ClipTitle.generated("Faster Clipboard History Search", locale: english) != nil)
  precondition(ClipTitle.generated("Café Menu Changes", locale: english) != nil)
  precondition(ClipTitle.generated("NONE", locale: english) == nil)
  precondition(
    ClipTitle.topic(generated: foreign, transcript: local, heard: "", locale: english)
      == ClipTitle.extract(local))
  precondition(
    ClipTitle.topic(generated: nil, transcript: foreign, heard: local, locale: english)
      == ClipTitle.extract(local))
  precondition(
    ClipTitle.topic(generated: nil, transcript: foreign, heard: "", locale: english) == nil)
  precondition(
    ClipTitle.topic(generated: nil, transcript: foreign, heard: "", locale: japanese) == foreign)
  precondition(
    ClipTitle.topic(
      generated: "Team Standup", transcript: "my password", heard: local, locale: english) == nil)
  print(
    "PASS · localised filename, mismatched generation and transcript rejected, private and date fallback"
  )
  print(
    "PASS · private topic names, stable pasteboard URLs, matching sidecars, date sorting, collisions and 30-day retention"
  )
}
