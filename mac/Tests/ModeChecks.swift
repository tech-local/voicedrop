import AppKit
import Foundation

func checkModes() {
  precondition(
    PasteMode.voice.next == .both && PasteMode.both.next == .text && PasteMode.text.next == .voice)
  let suite = "VoiceDrop.tests." + UUID().uuidString
  let store = UserDefaults(suiteName: suite)!
  defer { store.removePersistentDomain(forName: suite) }
  store.set(["com.apple.mail": true, "com.t3tools.t3code": false], forKey: "attachRecording")
  let rules = ModeRules(store: store)
  func target(_ bundle: String?, _ label: String?) -> ModeContext {
    ModeContext(bundle: bundle, model: label.flatMap(ModelPicker.match))
  }
  let codex = "com.openai.codex"
  let astra = target(codex, "GPT-6.3 Astra   Extra High")
  let low = target(codex, "GPT‑6.3 Astra (Low)")
  let chat = target("com.openai.chat", "GPT-6.3 Astra")
  let t3 = target("com.t3tools.t3code", "gpt-6.3-astra")
  let opencode = target("ai.opencode.desktop", "GPT-6.3 Astra")
  let sol = target(codex, "GPT-6.2 Sol High")
  precondition(astra == low && astra.model == "GPT-6.3 Astra")
  for level in ["Low", "Medium", "High", "Extra High", "Ultra", "Persistent"] {
    precondition(target(codex, "6.3 Astra " + level) == astra)
  }
  for label in ["gpt-6.1-terra", "gpt-6.1-sol", "gpt-6-luna", "gpt-5.6-luna"] {
    precondition(target(codex, label).key != nil && target(codex, label).automatic == .text)
  }
  precondition(sol.model == "GPT-6.2 Sol" && sol.automatic == .text)
  precondition(astra.automatic == .voice && chat.automatic == .voice)
  let neon = target(Client.t3.rawValue, "Gemini Neon, Extra")
  rules.set(.both, for: neon)
  precondition(
    neon.model == "Gemini Neon"
      && rules.preferred(target(Client.t3.rawValue, "Gemini Neon, High")) == .both)
  precondition(opencode.automatic == .text && t3.automatic == .text)
  precondition(target(codex, "GPT-6.2 Astra").automatic == .text)
  precondition(target("com.apple.Safari", "GPT-6.3 Astra").model == nil)
  precondition(target(codex, "GPT-6.3 Astra Preview").model == nil)
  precondition(target(codex, "Astra").model == nil && target(codex, "Auto").model == nil)
  precondition(target(codex, "Use GPT-6.3 Astra for this").model == nil)
  precondition(ModelPicker.match("Model: Claude Opus 4.7 (High)") == "Claude Opus 4.7")
  precondition(ModelPicker.match("Gemini 3.5 Flash") == "Gemini 3.5 Flash")
  precondition(ModelPicker.match("Composer 2.5") == "Composer 2.5")
  for app in Client.allCases {
    let route = target(app.rawValue, "GPT-6.3 Astra")
    precondition(route.automatic == ([.codex, .chatGPT].contains(app) ? .voice : .text))
  }
  rules.set(.both, for: astra)
  precondition(ModeRules(store: store).preferred(low) == .both)
  precondition(rules.preferred(chat) == .voice && rules.preferred(sol) == .text)
  precondition(rules.preferred(t3) == .text && rules.preferred(opencode) == .text)
  for unknown in [target(nil, nil), target(codex, nil), target("other", "GPT-6.3 Astra")] {
    rules.set(.voice, for: unknown)
    precondition(rules.preferred(unknown) == .text && rules.override(unknown) == nil)
  }
  rules.set(.voice, for: t3)
  rules.set(nil, for: astra)
  precondition(rules.preferred(low) == .voice && rules.override(astra) == nil)
  precondition(rules.preferred(t3) == .voice && rules.preferred(opencode) == .text)
  let mail = target("com.apple.mail", nil)
  precondition(rules.preferred(mail) == .both)
  store.set(
    ["com.apple.mail": true, codex: false, Client.t3.rawValue: true], forKey: "attachRecording")
  let upgraded = ModeRules(store: store)
  precondition(upgraded.preferred(astra) == .text && upgraded.preferred(chat) == .voice)
  precondition(upgraded.olderApps == ["com.apple.mail"])
  precondition(upgraded.preferred(target(codex, nil)) == .text)
  upgraded.set(nil, for: astra)
  precondition(ModeRules(store: store).preferred(astra) == .voice)
  rules.reset()
  precondition(rules.preferred(t3) == .text && rules.preferred(mail) == .text)
  print(
    "PASS · client and exact model defaults, thinking levels, isolated overrides, unknowns, legacy choices and Auto"
  )
}

// A focused composer with a separate transcript tree. Only picker metadata can
// be requested. Reading the editor, a chat row or a window title fails the test.
func checkPicker() {
  var roles = [
    0: "AXTextArea", 1: "AXGroup", 2: "AXPopUpButton", 3: "AXButton",
    4: "AXStaticText", 5: "AXToolbar", 6: "AXPopUpButton", 7: "AXGroup",
  ]
  var reads: [Int] = []
  var children = [1: [0, 2, 3, 4], 5: [6], 7: [1, 5]]
  let picker = PickerReader<Int>(
    role: { roles[$0] },
    parent: { [0: 1, 1: 7][$0] },
    children: { children[$0] ?? [] },
    isModelButton: { [2, 6].contains($0) },
    labels: {
      reads.append($0)
      precondition([2, 6].contains($0))
      return $0 == 2 ? ["GPT-6.3 Astra   Extra High"] : ["GPT-6.2 Sol"]
    })
  precondition(picker.model(near: 0) == "GPT-6.3 Astra" && reads == [2])
  roles[8] = "AXPopUpButton"
  roles[9] = "AXImage"
  children[1] = [0, 3, 8, 9, 2, 3, 3]
  let desktop = PickerReader<Int>(
    role: picker.role, parent: picker.parent, children: picker.children,
    isModelButton: { _ in false }, labels: picker.labels)
  precondition(desktop.model(near: 0, client: .codex) == "GPT-6.3 Astra")
  precondition(desktop.model(near: 0, client: .t3) == nil)
  // Attachments can occupy groups before the editor. Only the same
  // controls immediately after that field identify an unmarked model popup.
  roles[10] = "AXGroup"
  children[1] = [10, 0, 3, 8, 9, 2, 3]
  precondition(desktop.model(near: 0, client: .codex) == "GPT-6.3 Astra")
  children[1] = [8, 0, 3, 8, 9, 2, 3]
  precondition(desktop.model(near: 0, client: .codex) == nil)
  children[1] = [10, 0, 3, 8, 3, 2, 3]
  precondition(desktop.model(near: 0, client: .codex) == nil)
  // T3 Code 0.1.7 groups the editor above its attach / model / submit controls.
  children[1] = [0]
  children[7] = [1, 3, 2, 3]
  let t3 = PickerReader<Int>(
    role: picker.role, parent: picker.parent, children: picker.children,
    isModelButton: { _ in false },
    labels: { item in
      precondition(item == 2)
      return ["Gemini Neon, Extra"]
    })
  precondition(t3.model(near: 0, client: .t3) == "Gemini Neon")
  precondition(t3.model(near: 0, client: .codex) == nil)
  children[7] = [1, 8, 2, 3]
  precondition(t3.model(near: 0, client: .t3) == nil)
  children[7] = [1, 5]
  children[1] = [0, 8, 2, 6]
  precondition(picker.model(near: 0) == nil)
  children[1] = [0, 3, 4]
  precondition(picker.model(near: 0) == "GPT-6.2 Sol")
  reads.removeAll()
  roles[1] = "AXWindow"
  precondition(picker.model(near: 0) == nil && reads.isEmpty)
  roles[1] = "AXGroup"
  roles[0] = "AXWebArea"
  precondition(picker.model(near: 0) == nil && reads.isEmpty)
  print("PASS · bounded picker lookup, no draft reads, conflicting controls and non-editor focus")
}

private final class FakeSpeech: SpeechStream {
  var started = false
  var cancelled = false
  var partial: String?
  var data = Data()
  func start() {
    precondition(!started && !cancelled)
    started = true
  }
  func cancel() { cancelled = true }
  func add(_ pcm: Data) { data.append(pcm) }
  func finish(clip: URL, done: @escaping (Result<Transcript, TranscriptFailure>) -> Void) {
    preconditionFailure("No live transcription in tests")
  }
}

func checkTake() {
  let suite = "VoiceDrop.tests." + UUID().uuidString
  let store = UserDefaults(suiteName: suite)!
  defer { store.removePersistentDomain(forName: suite) }
  let rules = ModeRules(store: store)
  let codex = "com.openai.codex"
  var streams: [FakeSpeech] = []
  func make() -> SpeechStream {
    let stream = FakeSpeech()
    streams.append(stream)
    return stream
  }
  let local = Take(bundle: codex, rules: rules, makeSpeech: nil)
  local.resolve("GPT-6.2 Sol")
  local.cycle()
  precondition(!local.canTranscribe && local.mode == .voice && local.delivery() == nil)
  precondition(rules.override(local.context) == nil)
  let native = Take(bundle: codex, rules: rules, makeSpeech: make)
  native.resolve("GPT-6.3 Astra")
  precondition(native.mode == .voice && native.delivery() == nil)
  precondition(streams.count == 1 && streams[0].cancelled && !streams[0].started)
  native.cycle()
  let late = native.delivery() as! FakeSpeech
  precondition(native.mode == .both && !late.started && late !== streams[0])
  let next = Take(bundle: codex, rules: rules, makeSpeech: make)
  next.resolve("GPT-6.3 Astra")
  let live = streams.last!
  precondition(next.mode == .both && live.started)
  next.cycle()
  precondition(next.mode == .text && next.delivery() === live)
  live.partial = "A synthetic phrase"
  next.cycle()
  precondition(live.cancelled && next.mode == .voice && next.delivery() == nil)
  precondition(next.partial == live.partial)
  next.cycle()
  precondition(next.delivery() !== live && !streams.last!.started)
  // A tap belongs to the actual starting choice, even during model discovery.
  let early = Take(bundle: codex, rules: rules, makeSpeech: make)
  early.cycle()
  early.resolve("GPT-6.3 Astra")
  precondition(early.mode == .text && streams.last!.started, "Both + one early tap must be Text")
  precondition(rules.override(early.context) == .text)
  rules.reset()
  let rapid = Take(bundle: codex, rules: rules, makeSpeech: make)
  for _ in 0..<3 { rapid.cycle() }
  rapid.resolve("GPT-6.3 Astra")
  precondition(rapid.mode == .voice && !streams.last!.started && rapid.delivery() == nil)
  let initial = Take(bundle: codex, rules: rules, makeSpeech: make)
  initial.cycle(keyboard: true)
  precondition(initial.revealOnResolution && !streams.last!.started)
  initial.resolve("GPT-6.3 Astra")
  precondition(initial.mode == .both && streams.last!.started && initial.delivery() != nil)
  rules.reset()
  let silent = Take(bundle: codex, rules: rules, makeSpeech: make)
  silent.cycle(keyboard: true)
  var finished = false
  silent.whenResolved(hasClip: false) { finished = true }
  precondition(!finished && streams.last!.cancelled)
  silent.resolve("GPT-6.3 Astra")
  precondition(finished && !streams.last!.started && rules.override(silent.context) == .both)
  rules.reset()
  let delayed = Take(bundle: codex, rules: rules, makeSpeech: make)
  var deliveries = 0
  delayed.whenResolved {
    precondition(delayed.delivery() == nil && delayed.mode == .voice)
    deliveries += 1
  }
  precondition(deliveries == 0 && !streams.last!.started)
  delayed.resolve("GPT-6.3 Astra")
  delayed.resolve(nil)
  precondition(deliveries == 1 && !streams.last!.started)
  let unrelated = Take(bundle: "other", rules: rules, makeSpeech: make)
  unrelated.resolve(nil)
  precondition(unrelated.mode == .text && streams.last!.started)
  unrelated.disableTranscription()
  precondition(unrelated.mode == .voice && streams.last!.cancelled && unrelated.delivery() == nil)
  print(
    "PASS · local voice, late full-clip text, stream reuse and cancellation, opt-out and early choice"
  )
}

func checkNoWords(in directory: URL, board: NSPasteboard) throws {
  let suite = "VoiceDrop.tests." + UUID().uuidString
  let store = UserDefaults(suiteName: suite)!
  defer { store.removePersistentDomain(forName: suite) }
  let codex = Client.codex.rawValue
  func recording() -> Take {
    Take(bundle: codex, rules: ModeRules(store: store), makeSpeech: { FakeSpeech() })
  }
  let clip = directory.appendingPathComponent("empty-test.m4a")
  try Data("synthetic".utf8).write(to: clip)
  defer { try? FileManager.default.removeItem(at: clip) }
  let first = recording()
  first.resolve(ModelPicker.match("GPT-6.3 Astra High"))
  first.cycle()
  precondition(first.mode == .both)
  let empty = Transcriber.read(Data(#"{"text": "  "}"#.utf8), status: 200)
  let fallback = Handoff.prepare(clip: clip, result: empty, mode: first.mode, board: board)
  precondition(fallback?.warning == "No words heard" && fallback?.pastes == true)
  precondition(
    board.pasteboardItems?.count == 1 && board.string(forType: .fileURL) == clip.absoluteString)
  for thinking in ["High", "Extra High", "Low"] {
    let again = recording()
    again.resolve(ModelPicker.match("GPT-6.3 Astra " + thinking))
    precondition(again.mode == .both && again.delivery() != nil)
  }
  let other = recording()
  other.resolve("GPT-6.2 Sol")
  precondition(other.mode == .text)
  let unseen = recording()
  unseen.cycle()
  unseen.resolve(nil)
  precondition(unseen.mode == .voice && unseen.context.key == nil)
  let last = recording()
  last.resolve("GPT-6.3 Astra")
  precondition(last.mode == .both)
  print(
    "PASS · empty transcript delivers audio once and preserves Voice + text across holds and thinking levels"
  )
}
