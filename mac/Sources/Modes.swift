import Foundation

enum PasteMode: String, CaseIterable {
  case voice, both, text

  var title: String {
    switch self {
    case .voice: return "Voice only"
    case .both: return "Voice + text"
    case .text: return "Text only"
    }
  }

  var next: Self {
    switch self {
    case .voice: return .both
    case .both: return .text
    case .text: return .voice
    }
  }
}

// Only these desktop clients are eligible for a model picker lookup. A terminal,
// browser or embedded client cannot be identified from its host's bundle ID.
enum Client: String, CaseIterable {
  case codex = "com.openai.codex"
  case chatGPT = "com.openai.chat"
  case openCode = "ai.opencode.desktop"
  case t3 = "com.t3tools.t3code"
  case claude = "com.anthropic.claudefordesktop"
  case cursor = "com.todesktop.230313mzl4w4u92"
  case antigravity = "com.google.antigravity"
  case code = "com.microsoft.VSCode"
  case insiders = "com.microsoft.VSCodeInsiders"
  case windsurf = "com.exafunction.windsurf"
  case zed = "dev.zed.Zed"

  var name: String {
    switch self {
    case .codex: return "Codex"
    case .chatGPT: return "ChatGPT"
    case .openCode: return "OpenCode"
    case .t3: return "T3 Code"
    case .claude: return "Claude"
    case .cursor: return "Cursor"
    case .antigravity: return "Antigravity"
    case .code: return "VS Code"
    case .insiders: return "VS Code Insiders"
    case .windsurf: return "Windsurf"
    case .zed: return "Zed"
    }
  }
}

enum ModelPicker {
  // Only exact, versioned selections. Never store a raw UI label, a workspace
  // nickname, "Auto" or a family name without its model version.
  static let models = [
    "GPT-6.3 Astra", "GPT-6.2 Astra", "GPT-6.2 Sol", "GPT-6.1 Terra", "GPT-6.1 Sol",
    "GPT-6 Astra", "GPT-6 Sol", "GPT-6 Luna", "GPT-5.6 Luna",
    "GPT-5.5", "GPT-5.4", "GPT-5.4 mini", "GPT-5.3 Codex", "GPT-5.2 Codex",
    "Claude Fable 5.2", "Claude Opus 5.5", "Claude Sonnet 5.5", "Claude Haiku 5.5",
    "Claude Opus 5", "Claude Opus 4.8", "Claude Opus 4.7", "Claude Opus 4.6",
    "Claude Sonnet 4.6", "Claude Sonnet 4.5", "Claude Haiku 4.5",
    "Gemini Neon", "Gemini 3.5 Flash", "Gemini 3.1 Pro", "Gemini 3 Flash", "Gemini 2.5 Pro",
    "Composer 2.5", "Composer 2", "Composer 1.5",
  ]

  private static let labels: [String: String] = {
    var result: [String: String] = [:]
    for model in models {
      let name = normalise(model)
      result[name] = model
      if name.hasPrefix("gpt ") { result[String(name.dropFirst(4))] = model }
      if name.hasPrefix("claude ") { result[String(name.dropFirst(7))] = model }
    }
    return result
  }()

  private static func normalise(_ label: String) -> String {
    label.lowercased().split { $0.isWhitespace || "-‑–·,()".contains($0) }.joined(separator: " ")
  }

  static func match(_ label: String) -> String? {
    guard label.utf8.count <= 96, !label.contains(where: \.isNewline) else { return nil }
    var name = normalise(label)
    for prefix in ["model: ", "select model: ", "change model: ", "current model: "]
    where name.hasPrefix(prefix) {
      name.removeFirst(prefix.count)
      break
    }
    for suffix in [
      " persistent", " ultra", " extra high", " extra", " xhigh", " high", " medium", " low",
      " minimal",
      " max", " thinking",
    ] where name.hasSuffix(suffix) {
      name.removeLast(suffix.count)
      break
    }
    return labels[name]
  }
}

struct ModeContext: Equatable {
  let bundle: String?
  let client: Client?
  let model: String?

  init(bundle: String?, model: String? = nil) {
    self.bundle = bundle
    client = bundle.flatMap(Client.init)
    self.model = client == nil ? nil : model.flatMap { ModelPicker.models.contains($0) ? $0 : nil }
  }

  var key: String? {
    guard let client, let model else { return nil }
    return client.rawValue + "/" + model
  }

  var automatic: PasteMode {
    // https://help.openai.com/en/articles/20001743
    // A model's API capabilities don't imply that an app forwards M4A files.
    // https://opencode.ai/docs/attachments
    if (client == .codex || client == .chatGPT) && model == "GPT-6.3 Astra" { return .voice }
    return .text
  }
}

struct ModeRules {
  private let store: UserDefaults
  private let name = "pasteModes"
  private let legacy = "attachRecording"

  init(store: UserDefaults = .standard) {
    self.store = store
    // Honour an explicit 1.1 preference on the established audio route
    // only. Never extend an app-wide preference to another model.
    var old = earlier
    for client in [Client.codex, .chatGPT] {
      guard let attach = old.removeValue(forKey: client.rawValue) else { continue }
      let route = ModeContext(bundle: client.rawValue, model: "GPT-6.3 Astra")
      if override(route) == nil { set(attach ? .both : .text, for: route) }
    }
    if old != earlier { store.set(old, forKey: legacy) }
  }

  private var choices: [String: String] {
    store.dictionary(forKey: name) as? [String: String] ?? [:]
  }
  private var earlier: [String: Bool] { store.dictionary(forKey: legacy) as? [String: Bool] ?? [:] }

  func override(_ context: ModeContext) -> PasteMode? {
    guard let key = context.key, let value = choices[key] else { return nil }
    return PasteMode(rawValue: value)
  }

  func preferred(_ context: ModeContext) -> PasteMode {
    // Only retain explicit 1.1 app choices where there is no model picker.
    // Applying one to an AI client would silently change every model there.
    if context.client == nil, let id = context.bundle, earlier[id] == true { return .both }
    return override(context) ?? context.automatic
  }

  func set(_ mode: PasteMode?, for context: ModeContext) {
    guard let key = context.key else { return }
    var updated = choices
    updated[key] = mode?.rawValue
    store.set(updated, forKey: name)
  }

  var olderApps: [String] {
    earlier.filter { Client(rawValue: $0.key) == nil && $0.value }.keys.sorted()
  }

  func forgetOlderApp(_ bundle: String) {
    var old = earlier
    old.removeValue(forKey: bundle)
    store.set(old, forKey: legacy)
  }

  var saved: [ModeContext] {
    choices.keys.sorted().compactMap { key in
      let pair = key.components(separatedBy: "/")
      guard pair.count == 2 else { return nil }
      let context = ModeContext(bundle: pair[0], model: pair[1])
      return context.key == nil ? nil : context
    }
  }

  func reset() {
    store.removeObject(forKey: name)
    store.removeObject(forKey: legacy)
  }
}
