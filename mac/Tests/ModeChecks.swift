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
  precondition(sol.model == "GPT-6.2 Sol" && sol.automatic == .text)
  precondition(astra.automatic == .voice && chat.automatic == .voice)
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
  rules.reset()
  precondition(rules.preferred(t3) == .text && rules.preferred(mail) == .text)
  print(
    "PASS · client and exact model defaults, thinking levels, isolated overrides, unknowns, legacy choices and Auto"
  )
}
