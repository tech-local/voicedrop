import AVFoundation
import AppKit

// Offline checks for the opt-in path. No key, socket, microphone or general pasteboard.
func checkTranscription(in folder: URL, board: NSPasteboard) throws {
  checkFnKey()
  try checkVocabulary(in: folder)
  checkLiveSession()
  checkResponses()
  try checkHandoff(in: folder, board: board)
  try checkHistory(in: folder, board: board)
  try checkStreamRecorder(in: folder)
}

private func checkFnKey() {
  var gate = FnGate()
  func step(
    _ held: Bool, _ now: TimeInterval, alone: Bool = true, key: TimeInterval = 0, esc: Bool = false
  ) -> FnGate.Change? {
    gate.update(held: held, alone: alone, lastKey: key, escape: esc, now: now)
  }
  precondition(step(true, 10) == nil && step(true, 10.1) == nil)
  precondition(step(true, 10.2) == .press && step(true, 10.3) == nil)
  precondition(step(false, 11) == .release && gate.isIdle)
  // A tap.
  precondition(step(true, 20) == nil && step(false, 20.1) == nil && gate.isIdle)
  // Fn–Delete, pressed quickly.
  precondition(step(true, 30) == nil && step(true, 30.05, key: 30.04) == nil)
  precondition(step(true, 31, key: 30.04) == nil && !gate.isIdle)
  precondition(step(false, 32, key: 30.04) == nil && gate.isIdle)
  // A key bumped during a recording must not end it.
  precondition(step(true, 40) == nil && step(true, 40.2) == .press)
  precondition(step(true, 41, key: 40.9) == nil && step(true, 42, key: 41.9) == nil)
  precondition(step(false, 43, key: 41.9) == .release && gate.isIdle)
  // Esc discards. Holding on must not start again.
  precondition(step(true, 45) == nil && step(true, 45.2) == .press)
  precondition(step(true, 46, key: 45.9, esc: true) == .escape)
  precondition(step(true, 47, key: 45.9) == nil && step(false, 48, key: 45.9) == nil)
  precondition(gate.isIdle)
  // Another modifier was already down.
  precondition(step(true, 50, alone: false) == nil && step(true, 51) == nil)
  precondition(step(false, 52) == nil && gate.isIdle)
  // Typing that ended just before Fn went down.
  precondition(step(true, 60, key: 59.99) == nil && step(true, 60.2, key: 59.99) == .press)
  gate.reset()
  precondition(gate.isIdle)
  print(
    "PASS · Fn alone, taps, Fn combinations, other keys and Esc during a recording, recent typing")
}

private func checkVocabulary(in folder: URL) throws {
  precondition(
    Vocabulary.parse(Vocabulary.starter) == ["ChatGPT", "Codex", "Claude", "VoiceDrop"])
  let messy =
    "# note\n\n codex \r\nCodex\nbad<tag>\none two three four five six\n"
    + String(repeating: "x", count: 51)
  precondition(Vocabulary.parse(messy) == ["Codex"])
  let many = (1...150).map { "Term \($0)" }
  precondition(Vocabulary.parse(many.joined(separator: "\n")) == Array(many.suffix(100)))
  let long = (10...60).map { String(repeating: "a", count: 48) + "\($0)" }
  precondition(Vocabulary.parse(long.joined(separator: "\n")) == Array(long.suffix(20)))

  let home = folder.appendingPathComponent("Dictionary")
  try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
  let local = Vocabulary(file: home.appendingPathComponent("Dictionary.txt"))
  precondition(local.terms().isEmpty)
  try local.prepare()
  let mode =
    try FileManager.default.attributesOfItem(atPath: local.file.path)[.posixPermissions]
    as! NSNumber
  precondition(mode.intValue == 0o600)
  let handle = try FileHandle(forWritingTo: local.file)
  try handle.seekToEnd()
  try handle.write(contentsOf: Data("Infisical\n".utf8))
  try handle.close()
  try local.prepare()
  precondition(local.terms() == ["ChatGPT", "Codex", "Claude", "VoiceDrop", "Infisical"])
  let alias = Vocabulary(file: home.appendingPathComponent("Alias.txt"))
  try FileManager.default.createSymbolicLink(at: alias.file, withDestinationURL: local.file)
  precondition(alias.terms().isEmpty)
  print("PASS · dictionary limits, duplicates, unsafe lines, added terms kept, no linked files")
}

private func pcm(_ seconds: Double, level: Int16 = 3000) -> Data {
  [Int16](repeating: level, count: Int(seconds * Double(StreamRecorder.rate)))
    .withUnsafeBytes { Data($0) }
}

private func commits(_ messages: [String]) -> [Bool] {
  messages.map {
    let body = try! JSONSerialization.jsonObject(with: Data($0.utf8)) as! [String: Any]
    precondition(body["message_type"] as? String == "input_audio_chunk")
    precondition(body["sample_rate"] as? Int == StreamRecorder.rate)
    precondition(Data(base64Encoded: body["audio_base_64"] as! String)?.count == LiveSession.chunk)
    return body["commit"] as! Bool
  }
}

private func checkLiveSession() {
  let started = #"{"message_type":"session_started"}"#
  func text(_ words: String) -> String {
    #"{"message_type":"committed_transcript","text":"\#(words)"}"#
  }

  // Speech captured before the connection opens is kept.
  var live = LiveSession()
  precondition(live.add(pcm(0.25)).isEmpty)
  precondition(commits(live.receive(started)) == [false, false])
  precondition(live.receive("not JSON").isEmpty && live.result == nil)
  precondition(commits(live.finish()) == [false, false, true])
  precondition(live.add(pcm(1)).isEmpty && live.finish().isEmpty && live.result == nil)
  precondition(live.receive(text(" Hello. ")).isEmpty && live.result == .success("Hello."))

  // Released before the connection opens.
  var early = LiveSession()
  precondition(early.add(pcm(0.5)).isEmpty && early.finish().isEmpty)
  precondition(commits(early.receive(started)) == [false, false, false, false, true])

  // A long note splits at a real pause, not at a comma, and waits for every part.
  var long = LiveSession()
  _ = long.receive(started)
  precondition(!commits(long.add(pcm(22) + pcm(0.3, level: 0) + pcm(0.5))).contains(true))
  let pause = commits(long.add(pcm(0.5, level: 0)))
  precondition(pause == [false, false, false, true, false])
  let tail = commits(long.finish())
  precondition(tail.count >= 4 && tail.last == true && !tail.dropLast().contains(true))
  _ = long.receive(#"{"message_type":"partial_transcript","text":" One"}"#)
  precondition(long.preview == "One" && long.result == nil)
  _ = long.receive(text("One."))
  _ = long.receive(#"{"message_type":"partial_transcript","text":"Two"}"#)
  precondition(long.preview == "One. Two")
  precondition(long.result == nil)
  _ = long.receive(text("Two."))
  precondition(long.result == .success("One. Two."))

  // Without a pause, split before the service does.
  var steady = LiveSession()
  _ = steady.receive(started)
  let split = commits(steady.add(pcm(40)))
  precondition(split.firstIndex(of: true) == 329 && split.filter { $0 }.count == 1)

  for (type, message) in [
    ("quota_exceeded", "ElevenLabs credits used up"), ("auth_error", "Check your ElevenLabs key"),
    ("transcriber_error", "Transcription unavailable"),
  ] {
    var failed = LiveSession()
    _ = failed.receive(started)
    _ = failed.receive(#"{"message_type":"\#(type)","error":"detail"}"#)
    precondition(failed.result == .failure(TranscriptFailure(message: message)))
    precondition(failed.add(pcm(1)).isEmpty && failed.finish().isEmpty)
  }
  print("PASS · early speech, early release, long-note commits, joined text and service errors")
}

private func checkResponses() {
  let address = Transcriber.address(Transcriber.endpoint, terms: ["C++", "Tech Local"])
    .absoluteString
  precondition(address.hasPrefix("wss://api.elevenlabs.io/v1/speech-to-text/realtime?"))
  precondition(address.hasSuffix("&keyterms=C%2B%2B&keyterms=Tech%20Local"))
  func read(_ body: String, _ status: Int) -> Result<Transcript, TranscriptFailure> {
    Transcriber.read(Data(body.utf8), status: status)
  }
  func failure(_ message: String) -> Result<Transcript, TranscriptFailure> {
    .failure(TranscriptFailure(message: message))
  }
  precondition(
    read(#"{"text":" Hi. "}"#, 200) == .success(Transcript(text: "Hi.", model: Transcriber.batch)))
  precondition(read(#"{"text":"  "}"#, 200) == failure("No words heard"))
  precondition(
    read(#"{"detail":{"status":"quota_exceeded"}}"#, 401) == failure("ElevenLabs credits used up"))
  precondition(
    read(#"{"detail":{"status":"invalid_api_key"}}"#, 401) == failure("Check your ElevenLabs key"))
  precondition(read("<html>", 502) == failure("Transcription unavailable"))
  precondition(Transcriber.read(nil, status: nil) == failure("Transcription unavailable"))
  print("PASS · dictionary encoding, transcript, empty result, credits, key and outage responses")
}

private func checkHandoff(in folder: URL, board: NSPasteboard) throws {
  let clips = Clips(folder: folder.appendingPathComponent("Handoff"))
  try clips.prepare()
  let clip = clips.newURL()
  try Data("audio".utf8).write(to: clip)
  let words = Result<Transcript, TranscriptFailure>.success(
    Transcript(text: "Check the Fn key.", model: Transcriber.live))
  let note = clip.deletingPathExtension().appendingPathExtension("txt")

  let voice = Handoff.prepare(clip: clip, result: words, mode: .voice, board: board)!
  precondition(!voice.isText && voice.pastes && voice.warning == nil)
  precondition(
    board.pasteboardItems?.count == 1 && board.string(forType: .fileURL) == clip.absoluteString)
  precondition(!FileManager.default.fileExists(atPath: note.path))
  let slow = clips.newURL()
  try Data("older".utf8).write(to: slow)
  precondition(
    Handoff.prepare(clip: slow, result: words, mode: .text, superseded: true, board: board) == nil)
  precondition(
    board.changeCount == voice.stamp && SavedNote(clip: slow).text == "Check the Fn key.")
  for file in SavedNote(clip: slow).files { try FileManager.default.removeItem(at: file) }
  let previous = board.changeCount
  let other = Paste.copy(text: "User copied from History", board: board)!
  let delayed = clips.newURL()
  try Data("late".utf8).write(to: delayed)
  let late = Handoff.prepare(
    clip: delayed, result: words, mode: .both, expectedStamp: previous, board: board)
  precondition(
    late == nil && board.changeCount == other
      && board.string(forType: .string) == "User copied from History")
  precondition(SavedNote(clip: delayed).text == "Check the Fn key.")
  for file in SavedNote(clip: delayed).files { try FileManager.default.removeItem(at: file) }
  let text = Handoff.prepare(
    clip: clip, result: words, mode: .text, expectedStamp: other, board: board)!
  precondition(text.isText && text.pastes && text.warning == nil && text.stamp == board.changeCount)
  precondition(board.pasteboardItems?.count == 1 && board.string(forType: .fileURL) == nil)
  precondition(board.string(forType: .string) == "Check the Fn key.")
  precondition(SavedNote(clip: clip).text == "Check the Fn key.")
  try FileManager.default.removeItem(at: note)

  let files = Handoff.prepare(clip: clip, result: words, mode: .both, board: board)!
  precondition(!files.isText && files.pastes && files.warning == nil)
  precondition(
    board.pasteboardItems?.map { $0.string(forType: .fileURL) } == [
      clip.absoluteString, note.absoluteString,
    ])
  precondition(board.string(forType: .string) == nil)
  let saved = try String(contentsOf: note, encoding: .utf8)
  for part in [clip.lastPathComponent, Transcriber.live, "Dictionary.txt", "Check the Fn key."] {
    precondition(saved.contains(part))
  }
  let mode =
    try FileManager.default.attributesOfItem(atPath: note.path)[.posixPermissions] as! NSNumber
  precondition(mode.intValue == 0o600)

  // Even a local companion file failure must leave the audio on the clipboard.
  let existing = Handoff.prepare(clip: clip, result: words, mode: .both, board: board)!
  precondition(existing.warning != nil && board.string(forType: .fileURL) == clip.absoluteString)
  // A failure always copies audio. Only paste it if the user requested voice too.
  let failed = Result<Transcript, TranscriptFailure>.failure(.unavailable)
  for selection in [PasteMode.both, .text] {
    let audio = Handoff.prepare(clip: clip, result: failed, mode: selection, board: board)!
    precondition(audio.pastes == (selection == .both) && !audio.isText)
    precondition(audio.warning == "Transcription unavailable")
    precondition(board.string(forType: .fileURL) == clip.absoluteString)
  }

  precondition(clips.files().map(\.lastPathComponent) == [clip.lastPathComponent])
  var expired = Set<String>()
  clips.prune(now: Date().addingTimeInterval(31 * 86400)) { expired.insert($0.lastPathComponent) }
  precondition(expired == [clip.lastPathComponent, note.lastPathComponent])
  print(
    "PASS · voice, plain text or file pair by mode, private transcript, failure keeps audio, both files expire"
  )
}

private func checkHistory(in folder: URL, board: NSPasteboard) throws {
  let clips = Clips(folder: folder.appendingPathComponent("History"))
  try clips.prepare()
  var reports: [String] = []
  let history = HistoryMenu(clips: clips, board: board) { text, _ in reports.append(text) }
  let menu = history.item.submenu!
  func rows() -> [NSMenuItem] {
    history.menuNeedsUpdate(menu)
    menu.update()
    return menu.items
  }
  func choose(_ row: NSMenuItem, _ title: String) {
    let action = row.submenu!.items.first { $0.title == title }!
    _ = action.target!.perform(action.action!, with: action)
  }
  precondition(rows().map(\.title) == ["No Recordings Yet"])

  func clip(_ stamp: String) throws -> URL {
    let url = clips.folder.appendingPathComponent("VoiceDrop-\(stamp).m4a")
    try Data("audio".utf8).write(to: url)
    return url
  }
  let silent = try clip("2026-01-02-090807-AAAAAAAA")
  let spoken = try clip("2026-01-03-101112-BBBBBBBB")
  let words = "First line.\nTranscript:\n\n" + String(repeating: "long ", count: 30) + "end."
  let note = try SavedNote(clip: spoken).save(Transcript(text: words, model: Transcriber.live))
  precondition(SavedNote(clip: spoken).text == words && SavedNote(clip: silent).text == nil)

  let list = rows()
  precondition(list.count == 4 && list[0].isSectionHeader && list[2].isSeparatorItem)
  // Earlier days fold away and are read when opened.
  let earlier = list[3].submenu!
  precondition(list[3].isEnabled && earlier.items.isEmpty)
  history.menuNeedsUpdate(earlier)
  precondition(earlier.items.count == 1)
  let quiet = earlier.items[0]
  precondition(list[1].isEnabled && list[1].title.contains("First line. Transcript: long"))
  precondition(list[1].title.hasSuffix("…") && !list[1].title.contains("\n"))
  precondition(quiet.title.hasSuffix("No transcript"))
  precondition(quiet.submenu!.items.map(\.title) == ["Copy Recording", "Show in Finder"])

  choose(list[1], "Copy Transcript")
  precondition(board.string(forType: .string) == words)
  choose(list[1], "Copy Recording and Transcript")
  precondition(
    board.pasteboardItems?.compactMap { $0.string(forType: .fileURL) }
      .map { URL(string: $0)!.lastPathComponent } == [
        spoken.lastPathComponent, note.lastPathComponent,
      ])
  choose(quiet, "Copy Recording")
  precondition(board.pasteboardItems?.count == 1)
  try FileManager.default.removeItem(at: silent)
  choose(quiet, "Copy Recording")
  precondition(
    reports == [
      "Transcript copied", "Recording and transcript copied", "Recording copied",
      "File no longer available",
    ])
  print("PASS · history by day, transcripts and files copied again, missing files reported")
}

private func checkStreamRecorder(in folder: URL) throws {
  let clips = Clips(folder: folder.appendingPathComponent("Stream"))
  try clips.prepare()
  let url = clips.pendingURL()
  var streamed = Data()
  let recorder = try StreamRecorder(url: url) { streamed.append($0) }
  let tone = (0..<6000).map { Int16(3276.8 * sin(2 * Double.pi * 440 * Double($0) / 24000)) }
    .withUnsafeBytes { Data($0) }
  recorder.queue.sync { recorder.receive(tone) }
  precondition(streamed.isEmpty)
  recorder.begin(limit: 1)
  for _ in 0..<6 { recorder.queue.sync { recorder.receive(tone) } }
  recorder.updateMeters()
  precondition(streamed.count == LiveSession.second && recorder.currentTime == 1)
  precondition(abs(recorder.peakPower(forChannel: 0) + 20) < 0.5)
  precondition(abs(recorder.averagePower(forChannel: 0) + 23) < 0.5)
  recorder.stop()
  let saved = try AVAudioFile(forReading: url)
  precondition(saved.length >= 24000 && saved.fileFormat.sampleRate == 24000)
  print("PASS · one capture feeds the saved clip and the stream, levels and time limit")
}
