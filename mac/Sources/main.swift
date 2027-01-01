import AVFoundation
import AppKit
import ServiceManagement

// A finished recording until it is pasted or copied. Each one keeps its own destination.
private final class Job {
  let clip: Clip
  // Freeze the filename if the user opens History or copies the pending clip
  // before transcription completes. An existing clipboard path must keep working.
  var canName = true
  let mode: PasteMode
  var transcriber: SpeechStream?
  let expectedStamp = NSPasteboard.general.changeCount
  var superseded = false
  var target: Destination?
  init(_ clip: Clip, _ mode: PasteMode, _ transcriber: SpeechStream?, _ target: Destination?) {
    self.mode = mode
    self.clip = clip
    self.transcriber = transcriber
    self.target = target
  }
}

@MainActor final class VoiceDrop: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate
{
  private let tray = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let key = Shortcut()
  private let badge = Badge()
  private var capture: Capture?
  private var naming: LocalTitle?
  private var destination: Destination?
  private var hold = Hold()
  private var terminating = false
  private var last: URL?
  private var jobs: [Job] = []
  private var take: Take?
  private let rules = ModeRules()
  private var lastContext: ModeContext?
  private var apiKey: String?
  private lazy var history = HistoryMenu { [weak self] text, copied in
    self?.badge.flash(text, warning: !copied)
  }
  private var voiceOverChange: NSKeyValueObservation?
  private var shortcutNote: String?
  private var window: SetupWindow?
  private var statusCheck: Timer?
  private var previousStatus: SetupStatus?
  private var accessRequested = false

  private var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }
  private var autoPaste: Bool { !UserDefaults.standard.bool(forKey: "copyOnly") }
  private var transcribing: Bool {
    UserDefaults.standard.bool(forKey: "transcribe") && apiKey != nil
  }
  private var voiceOver: Bool { NSWorkspace.shared.isVoiceOverEnabled }
  private var preference = ShortcutPreference.load(from: .standard)
  private var fnSettings: FnSettings?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu()
    menu.delegate = self
    tray.menu = menu
    NSApp.mainMenu = Self.editMenu()
    key.pressed = { [weak self] in self?.keyChanged($0) }
    key.cycle = { [weak self] in self?.cycle(keyboard: true) }
    badge.onCycle = { [weak self] in self?.cycle(keyboard: false) }
    key.cancel = { [weak self] in self?.cancel() }
    key.escaped = { [weak self] in
      if self?.hold.isRecording == true { self?.cancel() }
    }
    let space = NSWorkspace.shared.notificationCenter
    for note in [
      NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
      NSWorkspace.screensDidSleepNotification,
    ] {
      space.addObserver(self, selector: #selector(interrupt), name: note, object: nil)
    }
    space.addObserver(
      self, selector: #selector(switched), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    space.addObserver(
      self, selector: #selector(switched), name: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil)
    voiceOverChange = NSWorkspace.shared.observe(\.isVoiceOverEnabled) { [weak self] _, _ in
      DispatchQueue.main.async { [weak self] in
        self?.interrupt()
        self?.configureShortcut()
        self?.refreshSetup()
        self?.announceShortcut()
      }
    }
    Clips.local.prune()
    last = Clips.local.files().first
    if UserDefaults.standard.bool(forKey: "transcribe") {
      apiKey = KeyStore.read()
      if apiKey == nil { badge.flash("Add your ElevenLabs key in VoiceDrop", warning: true) }
    }
    configureShortcut()
    if !UserDefaults.standard.bool(forKey: "openedSetup") || key.active == nil {
      showSetup()
    } else if key.active != preference.choice {
      announceShortcut()
    }
  }

  // Never visible, but ⌘V needs it when pasting a key into the setup window.
  private static func editMenu() -> NSMenu {
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(
      withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let bar = NSMenu()
    bar.addItem(NSMenuItem())
    let holder = NSMenuItem()
    holder.submenu = edit
    bar.addItem(holder)
    return bar
  }

  private func configureShortcut() {
    let preferred = preference.choice
    fnSettings = preferred == .fn ? .current : nil
    key.configure(preferred: preference, voiceOver: voiceOver, settings: fnSettings)
    if awaitingText { key.allowEscape(true) }
    if key.active == nil {
      shortcutNote = "All busy. Choose a shortcut to retry."
    } else if preferred == .fn {
      shortcutNote =
        key.active != .fn && preference.canUseFn(fnSettings)
        ? "Fn unavailable. Choose Fn to retry." : nil
    } else if key.active != preferred && preferred.allowed(voiceOver: voiceOver) {
      shortcutNote = preferred.name + " is already in use."
    } else {
      shortcutNote = nil
    }
    icon()
  }

  // Never replace a shortcut in the middle of a take, even if permissions change.
  private func followFnSettings() {
    guard hold == .idle, let fnSettings, fnSettings != .current else { return }
    configureShortcut()
    refreshSetup()
    if window?.isVisible != true { announceShortcut() }
  }

  private func announceShortcut() {
    if let active = key.active {
      badge.flash("Hold " + active.name + " to record", symbol: "keyboard", seconds: 4)
    } else {
      badge.flash("Choose a shortcut in VoiceDrop", warning: true, seconds: 4)
    }
  }

  @objc private func chooseShortcut(_ sender: NSPopUpButton) {
    guard let raw = sender.selectedItem?.representedObject as? String,
      let choice = ShortcutChoice(rawValue: raw)
    else { return }
    if hold != .idle {
      shortcutNote = "Finish recording before changing."
    } else if choice == .fn || key.select(choice, voiceOver: voiceOver) {
      if preference.choice != choice {
        preference = ShortcutPreference(choice: choice)
        preference.save(to: .standard)
      }
      configureShortcut()
    } else {
      shortcutNote = choice.name + " is already in use."
    }
    refreshSetup()
  }

  private func icon() {
    let live = hold.isRecording
    let image = NSImage(
      systemSymbolName: live ? "mic.circle.fill" : "waveform.circle",
      accessibilityDescription: live ? "VoiceDrop recording" : "VoiceDrop")
    image?.isTemplate = true
    tray.button?.image = image
    tray.button?.contentTintColor = live ? .systemRed : nil
    tray.button?.toolTip =
      key.active.map { "VoiceDrop · Hold " + $0.name + " to record" }
      ?? "VoiceDrop · Choose a shortcut"
  }

  private func item(_ menu: NSMenu, _ title: String, _ action: Selector? = nil, check: Bool = false)
  {
    let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
    row.target = self
    row.state = check ? .on : .off
    menu.addItem(row)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    followFnSettings()
    for job in jobs { job.canName = false }
    menu.removeAllItems()
    item(
      menu,
      key.active.map { "VoiceDrop    ·    Hold " + $0.name } ?? "VoiceDrop    ·    Shortcut busy")
    if hold.isRecording { item(menu, "Cancel Recording", #selector(cancel)) }
    item(menu, "Set Up VoiceDrop…", #selector(showSetup))
    item(menu, "Paste Modes…", #selector(showModes))
    if microphone != .authorized { item(menu, "Allow Microphone…", #selector(requestMic)) }
    if fnSettings?.trusted == false || (autoPaste && !Paste.trusted) {
      item(menu, "Allow Accessibility…", #selector(requestAccessibility))
    }
    menu.addItem(.separator())
    item(menu, "Paste on Release", #selector(togglePaste), check: autoPaste)
    item(
      menu, "Transcribe with ElevenLabs", #selector(toggleTranscription), check: transcribing)
    if transcribing {
      item(menu, "Edit Dictionary…", #selector(openDictionary))
      item(menu, "Copy Last Transcript", lastText == nil ? nil : #selector(copyTranscript))
    }
    item(menu, "Name Files by Topic", #selector(toggleTitles), check: ClipTitle.enabled)
    menu.addItem(history.item)
    item(menu, "Copy Last Recording", last == nil ? nil : #selector(copyLast))
    item(menu, "Show Recordings in Finder", #selector(folder))
    item(menu, "Moved to Bin after \(Clips.days) days")
    menu.addItem(.separator())
    item(menu, "Open at Login", #selector(login), check: SMAppService.mainApp.status == .enabled)
    item(menu, "Quit VoiceDrop", #selector(quit))
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showSetup()
    return true
  }

  @objc private func showSetup() {
    followFnSettings()
    if window == nil {
      let panel = SetupWindow(icon: NSApp.applicationIconImage)
      panel.delegate = self
      panel.microphone.target = self
      panel.microphone.action = #selector(requestMic)
      panel.accessibility.target = self
      panel.accessibility.action = #selector(requestAccessibility)
      panel.keyboard.target = self
      panel.keyboard.action = #selector(keyboardSettings)
      panel.shortcut.target = self
      panel.shortcut.action = #selector(chooseShortcut(_:))
      panel.transcription.target = self
      panel.transcription.action = #selector(manageTranscription)
      panel.modes.target = self
      panel.modes.action = #selector(showModes)
      panel.paste.target = self
      panel.paste.action = #selector(togglePaste)
      panel.center()
      window = panel
    }
    refreshSetup()
    NSApp.activate()
    window?.makeKeyAndOrderFront(nil)
    UserDefaults.standard.set(true, forKey: "openedSetup")
    statusCheck?.invalidate()
    statusCheck = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.followFnSettings()
        self?.refreshSetup(force: false)
      }
    }
  }

  @objc private func showModes() {
    if window?.isVisible != true { showSetup() }
    guard let window, window.attachedSheet == nil else { return }
    let sheet = ModeSettings(rules: rules, recent: lastContext, transcribing: transcribing)
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.beginSheet(sheet)
  }

  func windowWillClose(_ notification: Notification) {
    statusCheck?.invalidate()
    statusCheck = nil
  }

  private func refreshSetup(force: Bool = true) {
    guard let window else { return }
    let status = SetupStatus(
      microphone: microphone, pasteOnRelease: autoPaste,
      trusted: autoPaste && Paste.trusted, accessRequested: accessRequested,
      transcribing: transcribing, fn: fnSettings)
    guard force || status != previousStatus else { return }
    previousStatus = status
    window.refresh(status, active: key.active, voiceOver: voiceOver, note: shortcutNote)
  }

  private func privacy(_ section: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + section)
    {
      NSWorkspace.shared.open(url)
    }
  }

  @objc private func requestMic() {
    guard microphone == .notDetermined else { return privacy("Microphone") }
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] allowed in
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.refreshSetup()
        if self.window?.isVisible != true {
          if allowed {
            self.announceShortcut()
          } else {
            self.badge.flash("Allow microphone in VoiceDrop", warning: true, seconds: 4)
          }
        }
      }
    }
  }

  @objc private func keyboardSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }

  @objc private func requestAccessibility() {
    if AXIsProcessTrusted() {
      guard autoPaste && !CGPreflightPostEventAccess() else { return privacy("Accessibility") }
      _ = CGRequestPostEventAccess()
    } else if accessRequested {
      privacy("Accessibility")
    } else {
      let option = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
      _ = AXIsProcessTrustedWithOptions([option: true] as CFDictionary)
    }
    accessRequested = true
    refreshSetup()
  }

  @objc private func toggleTitles() {
    UserDefaults.standard.set(ClipTitle.enabled, forKey: "privateFilenames")
    if !ClipTitle.enabled {
      naming?.stop()
      naming = nil
    }
  }

  @objc private func togglePaste() {
    UserDefaults.standard.set(autoPaste, forKey: "copyOnly")
    destination = nil
    for job in jobs { job.target = nil }
    refreshSetup()
    if autoPaste && !Paste.trusted && window?.isVisible != true { showSetup() }
  }

  @objc private func toggleTranscription() {
    if apiKey == nil { apiKey = KeyStore.read() }
    guard apiKey != nil else {
      showSetup()
      return manageTranscription()
    }
    UserDefaults.standard.set(
      !UserDefaults.standard.bool(forKey: "transcribe"), forKey: "transcribe")
    if !transcribing { stopTranscription() }
    refreshSetup()
  }

  @objc private func manageTranscription() {
    guard let window, window.attachedSheet == nil else { return }
    if apiKey == nil { apiKey = KeyStore.read() }
    window.askForKey(saved: apiKey != nil) { [weak self] in self?.applyKey($0) }
  }

  private func applyKey(_ choice: KeyChoice) {
    switch choice {
    case .cancel: return
    case .remove:
      guard KeyStore.remove() else { return badge.flash("Can’t update keychain", warning: true) }
      apiKey = nil
      UserDefaults.standard.set(false, forKey: "transcribe")
      stopTranscription()
    case .turnOn(let new):
      if let new {
        guard KeyStore.save(new) else { return badge.flash("Can’t update keychain", warning: true) }
        stopTranscription()
        apiKey = new
      }
      UserDefaults.standard.set(true, forKey: "transcribe")
      try? Clips.local.prepare()
      try? Vocabulary.local.prepare()
    }
    refreshSetup()
  }

  private func stopTranscription() {
    destination = nil
    take?.disableTranscription()
    if hold.isRecording { badge.transcriptionOff() }
    for job in jobs where job.transcriber != nil {
      job.transcriber?.cancel()
      job.target = nil
      deliver(job, .failure(TranscriptFailure(message: "Transcription off")))
    }
  }

  @objc private func openDictionary() {
    do {
      try Clips.local.prepare()
      try Vocabulary.local.prepare()
      if NSWorkspace.shared.open(Vocabulary.local.file) { return }
    } catch {}
    badge.flash("Can’t open Dictionary", warning: true)
  }

  private var lastText: String? { last.flatMap { SavedNote(clip: $0).text } }

  @objc private func copyTranscript() {
    if let text = lastText, Paste.copy(text: text) != nil { badge.flash("Transcript copied") }
  }

  @objc private func copyLast() {
    if let last, Paste.copy(last) != nil {
      badge.flash("Recording copied")
    } else {
      badge.flash("File no longer available", warning: true)
    }
  }

  @objc private func folder() {
    do {
      try Clips.local.prepare()
      if NSWorkspace.shared.open(Clips.local.folder) { return }
    } catch {}
    badge.flash("Can’t open Recordings", warning: true)
  }

  @objc private func login() {
    do {
      switch SMAppService.mainApp.status {
      case .enabled: try SMAppService.mainApp.unregister()
      case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
      default: try SMAppService.mainApp.register()
      }
    } catch { badge.flash("Check Login Items in Settings", warning: true) }
  }

  @objc private func quit() { NSApp.terminate(nil) }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard capture != nil else { return .terminateNow }
    terminating = true
    destination = nil
    stop()
    return .terminateLater
  }

  @objc private func switched(_ notification: Notification) {
    let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    let pid = app?.processIdentifier
    if app != nil { followFnSettings() }
    if let target = destination, target.pid != pid { destination = nil }
    for job in jobs where job.target?.pid != pid { job.target = nil }
  }

  // Sleep or a locked screen ends a recording. Keep it, but don't paste into whatever comes next.
  @objc private func interrupt() {
    key.reset()
    destination = nil
    for job in jobs { job.target = nil }
    stop()
  }

  @objc private func cancel() {
    destination = nil
    // Cancelling a new recording must not lose the words from the one before it.
    if !hold.isRecording { dropJobs() }
    stop(discard: true)
  }

  private var awaitingText: Bool { jobs.contains { $0.transcriber != nil } }

  private func dropJobs() {
    let waiting = awaitingText
    for job in jobs { job.transcriber?.cancel() }
    jobs = []
    guard waiting, !hold.isRecording else { return }
    key.allowEscape(false)
    if hold == .idle {
      badge.flash("Text cancelled · Audio saved", symbol: "waveform", seconds: 1.8)
    }
  }

  private func remove(_ job: Job) -> Bool {
    guard let index = jobs.firstIndex(where: { $0 === job }) else { return false }
    jobs.remove(at: index)
    if !awaitingText && !hold.isRecording { key.allowEscape(false) }
    return true
  }

  private func keyChanged(_ down: Bool) {
    if !down { return stop() }
    guard !terminating else { return }
    if key.active == .fn {
      followFnSettings()
      guard key.active == .fn else { return }
    }
    guard microphone == .authorized else {
      badge.flash(
        "Allow microphone in VoiceDrop", symbol: "mic.slash.fill", warning: true, seconds: 3)
      return
    }
    guard hold.begin() else { return }
    // A late response can finish its History entry, but must never paste into
    // a subsequent hold, even before that newer recording has been saved.
    jobs.removeAll { $0.transcriber == nil }
    for job in jobs {
      job.target = nil
      job.superseded = true
    }
    icon()
    key.cyclingEnabled = true
    key.allowEscape(true)
    let app = NSWorkspace.shared.frontmostApplication
    let makeSpeech: (() -> SpeechStream)?
    if transcribing, let apiKey {
      makeSpeech = { Transcriber(key: apiKey, terms: Vocabulary.local.terms()) }
    } else {
      makeSpeech = nil
    }
    let take = Take(bundle: app?.bundleIdentifier, rules: rules, makeSpeech: makeSpeech)
    self.take = take
    naming = LocalTitle.begin()
    let lookup = take.context.client != nil && AXIsProcessTrusted()
    badge.warm(
      mode: lookup && take.canTranscribe ? nil : take.mode, fn: key.cyclingEnabled,
      transcribing: take.canTranscribe)
    let session = Capture(
      makeRecorder: take.recorder(observe: naming?.observe),
      level: { [weak self] t, db, peak in
        guard let self, self.hold.isRecording else { return }
        self.badge.update(t, db, peak)
      },
      finished: { [weak self, weak take] clip, error in
        guard let self, let take, self.hold != .cancelling, !self.terminating else {
          self?.complete(clip, error)
          return
        }
        take.whenResolved(hasClip: clip != nil) { [weak self] in self?.complete(clip, error) }
      })
    capture = session
    session.start()

    let paste = autoPaste && Paste.trusted
    let target = paste || lookup ? Destination(app: app, inspectModel: lookup) : nil
    destination = paste ? target : nil
    if !lookup || target == nil {
      resolve(take, model: nil)
    } else {
      // Bound even a stalled client. A late snapshot cannot authorise a
      // paste once we have committed to an unidentified destination.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self, weak take] in
        guard let self, let take, self.take === take, !take.resolved else { return }
        self.destination = nil
        self.resolve(take, model: nil)
      }
    }
    target?.capture { [weak self, weak take] model in
      guard let self, let take, self.take === take, !take.resolved else { return }
      self.resolve(take, model: model)
    }
  }

  private func resolve(_ take: Take, model: String?) {
    take.resolve(model)
    guard self.take === take, hold.isRecording, take.canTranscribe, take.context.client != nil
    else {
      return
    }
    if take.revealOnResolution {
      badge.revealMode(take.mode)
    } else {
      badge.setMode(take.mode, animated: false)
    }
  }

  private func cycle(keyboard: Bool) {
    guard hold.isRecording, let take else { return }
    guard take.canTranscribe else { return badge.transcriptionOff() }
    take.cycle(keyboard: keyboard)
    guard take.resolved else { return }
    if keyboard { badge.revealMode(take.mode) } else { badge.setMode(take.mode) }
  }

  private func clearRecordingUI() {
    key.cyclingEnabled = false
    badge.endRecording()
    key.allowEscape(awaitingText)
    icon()
  }

  private func stop(discard: Bool = false) {
    guard hold.stop(discard: discard) else { return }
    if discard || terminating { take?.cancel() }
    capture?.stop(discard: discard)
    clearRecordingUI()
  }

  private func complete(_ clip: Clip?, _ reason: String?) {
    let wasRecording = hold.isRecording
    let result = hold.finish(automatic: clip?.automatic == true)
    capture = nil
    let take = self.take
    self.take = nil
    let title = naming
    naming = nil
    title?.stop()
    if wasRecording { clearRecordingUI() }
    if result == .discard, let clip { try? FileManager.default.removeItem(at: clip.url) }
    // Quitting keeps the recording in History, without waiting for its words.
    if terminating {
      take?.cancel()
      return NSApp.reply(toApplicationShouldTerminate: true)
    }
    if result == .discard {
      take?.cancel()
      return badge.flash("Recording cancelled", symbol: "xmark", cancelled: true, seconds: 1.4)
    }
    guard let recording = clip else {
      take?.cancel()
      destination = nil
      badge.flash(reason ?? "Recording unavailable", symbol: "mic.slash.fill", warning: true)
      return
    }
    let live = take?.delivery()
    let preview = live?.partial ?? take?.partial
    let subject =
      title == nil
      ? ClipTitle.topic(generated: nil, transcript: preview) : title?.title(fallback: preview)
    let url = ClipTitle.enabled ? ClipTitle.apply(subject, to: recording.url) : recording.url
    let clip = Clip(url: url, seconds: recording.seconds, automatic: recording.automatic)
    last = clip.url
    defer { Clips.local.prune() }
    lastContext = take?.context
    let job = Job(
      clip, take?.mode ?? .voice, live, result == .paste && autoPaste ? destination : nil)
    destination = nil
    jobs.append(job)
    if let live {
      badge.flash("Transcribing…", symbol: "text.bubble", seconds: 16)
      key.allowEscape(true)
      live.finish(clip: clip.url) { [weak self] in self?.deliver(job, $0) }
      return
    }
    guard let handoff = Handoff.prepare(clip: clip.url, mode: .voice) else {
      _ = remove(job)
      badge.flash("Saved · Check Recordings", warning: true)
      return
    }
    handOver(job, handoff, after: 0.06)
  }

  private func deliver(_ job: Job, _ result: Result<Transcript, TranscriptFailure>) {
    guard jobs.contains(where: { $0 === job }), job.transcriber != nil else { return }
    job.transcriber = nil
    var savedURL = job.clip.url
    if ClipTitle.enabled, job.canName, case .success(let words) = result,
      ClipTitle.Name(savedURL)?.title == nil
    {
      savedURL = ClipTitle.apply(
        ClipTitle.topic(generated: nil, transcript: words.text), to: savedURL)
      if last == job.clip.url { last = savedURL }
    }
    guard
      let handoff = Handoff.prepare(
        clip: savedURL, result: result, mode: job.mode, superseded: job.superseded,
        expectedStamp: job.expectedStamp)
    else {
      _ = remove(job)
      if !job.superseded { tell("Saved · Check Recordings", warning: true) }
      return
    }
    handOver(job, handoff, after: 0)
  }

  private func handOver(_ job: Job, _ handoff: Handoff, after delay: TimeInterval) {
    guard handoff.pastes, autoPaste, job.target != nil else {
      _ = remove(job)
      copied(handoff)
      return
    }
    pasteWhenReleased(
      job, handoff, since: ProcessInfo.processInfo.systemUptime, after: delay)
  }

  // A finished note must not cover the meter of a recording that has already started.
  private func tell(
    _ text: String, symbol: String = "checkmark", warning: Bool = false, seconds: Double = 1.65
  ) {
    guard !hold.isRecording else { return }
    badge.flash(text, symbol: symbol, warning: warning, seconds: seconds)
  }

  private func copied(_ handoff: Handoff) {
    if let warning = handoff.warning {
      tell(warning + " · Audio copied", symbol: "doc.on.doc", warning: true, seconds: 4)
    } else {
      tell(
        (handoff.isText ? "Text" : "Audio") + " copied · ⌘V to paste", symbol: "doc.on.doc",
        seconds: 2.5)
    }
  }

  private func pasteWhenReleased(
    _ job: Job, _ handoff: Handoff, since: TimeInterval, after delay: TimeInterval
  ) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
      guard let self, self.jobs.contains(where: { $0 === job }) else { return }
      let action = Paste.readiness(
        flags: CGEventSource.flagsState(.combinedSessionState),
        elapsed: ProcessInfo.processInfo.systemUptime - since)
      if action == .wait {
        self.pasteWhenReleased(job, handoff, since: since, after: 0.06)
        return
      }
      guard action == .send, self.autoPaste, Paste.trusted, let target = job.target else {
        self.finishPaste(job, handoff, since: since, current: false)
        return
      }
      target.check { [weak self] current in
        self?.finishPaste(job, handoff, since: since, current: current)
      }
    }
  }

  private func finishPaste(_ job: Job, _ handoff: Handoff, since: TimeInterval, current: Bool) {
    guard remove(job), !job.superseded else { return }
    guard NSPasteboard.general.changeCount == handoff.stamp else {
      return tell("Saved · Check Recordings", symbol: "folder", seconds: 2)
    }
    guard current, autoPaste, Paste.trusted, let target = job.target,
      NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid,
      Paste.readiness(
        flags: CGEventSource.flagsState(.combinedSessionState),
        elapsed: ProcessInfo.processInfo.systemUptime - since) == .send,
      Paste.send(to: target.pid)
    else { return copied(handoff) }
    if let warning = handoff.warning {
      tell(warning + " · Audio pasted", warning: true, seconds: 4)
    } else {
      tell(
        (handoff.isText ? "Pasted   " : "Clip ready   ") + clockText(job.clip.seconds),
        seconds: 1.2)
    }
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { VoiceDrop() }
app.delegate = delegate
app.run()
