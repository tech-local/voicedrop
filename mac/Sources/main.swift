import AVFoundation
import AppKit
import ServiceManagement

final class VoiceDrop: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
  private let tray = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let key = Shortcut()
  private let badge = Badge()
  private var capture: Capture?
  private var destination: Destination?
  private var hold = Hold()
  private var terminating = false
  private var last: URL?
  private var generation = 0
  private var voiceOverChange: NSKeyValueObservation?
  private var shortcutNote: String?
  private var window: SetupWindow?
  private var statusCheck: Timer?
  private var previousStatus: SetupStatus?
  private var pasteRequested = false

  private var microphone: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }
  private var autoPaste: Bool { !UserDefaults.standard.bool(forKey: "copyOnly") }
  private var voiceOver: Bool { NSWorkspace.shared.isVoiceOverEnabled }
  private var preferred: ShortcutChoice {
    ShortcutChoice(rawValue: UserDefaults.standard.string(forKey: "shortcut") ?? "")
      ?? .controlOptionSpace
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu()
    menu.delegate = self
    tray.menu = menu
    key.pressed = { [weak self] in self?.keyChanged($0) }
    key.cancel = { [weak self] in self?.cancel() }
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
    configureShortcut()
    if !UserDefaults.standard.bool(forKey: "openedSetup") || key.active == nil {
      showSetup()
    } else if key.active != preferred {
      announceShortcut()
    }
  }

  private func configureShortcut() {
    key.configure(preferred: preferred, voiceOver: voiceOver)
    if key.active == nil {
      shortcutNote = "All busy. Choose a shortcut to retry."
    } else if key.active != preferred && preferred.allowed(voiceOver: voiceOver) {
      shortcutNote = preferred.name + " is already in use."
    } else {
      shortcutNote = nil
    }
    icon()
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
    } else if key.select(choice, voiceOver: voiceOver) {
      UserDefaults.standard.set(choice.rawValue, forKey: "shortcut")
      shortcutNote = nil
      icon()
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
    menu.removeAllItems()
    item(
      menu,
      key.active.map { "VoiceDrop    ·    Hold " + $0.name } ?? "VoiceDrop    ·    Shortcut busy")
    if hold.isRecording { item(menu, "Cancel Recording", #selector(cancel)) }
    item(menu, "Set Up VoiceDrop…", #selector(showSetup))
    if microphone != .authorized { item(menu, "Allow Microphone…", #selector(requestMic)) }
    if autoPaste && !Paste.trusted {
      item(menu, "Allow Accessibility for Paste…", #selector(requestPaste))
    }
    menu.addItem(.separator())
    item(menu, "Paste on Release", #selector(togglePaste), check: autoPaste)
    item(menu, "Copy Last Recording", last == nil ? nil : #selector(copyLast))
    item(menu, "Show Recordings in Finder", #selector(folder))
    item(menu, "Moved to Bin after 7 days")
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
    if window == nil {
      let panel = SetupWindow(icon: NSApp.applicationIconImage)
      panel.delegate = self
      panel.microphone.target = self
      panel.microphone.action = #selector(requestMic)
      panel.accessibility.target = self
      panel.accessibility.action = #selector(requestPaste)
      panel.shortcut.target = self
      panel.shortcut.action = #selector(chooseShortcut(_:))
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
      self?.refreshSetup(force: false)
    }
  }

  func windowWillClose(_ notification: Notification) {
    statusCheck?.invalidate()
    statusCheck = nil
  }

  private func refreshSetup(force: Bool = true) {
    guard let window else { return }
    let status = SetupStatus(
      microphone: microphone, pasteOnRelease: autoPaste,
      trusted: autoPaste && Paste.trusted, pasteRequested: pasteRequested)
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

  @objc private func requestPaste() {
    guard !Paste.trusted else { return privacy("Accessibility") }
    if AXIsProcessTrusted() && !CGPreflightPostEventAccess() {
      _ = CGRequestPostEventAccess()
    } else if pasteRequested {
      privacy("Accessibility")
    } else {
      let option = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
      _ = AXIsProcessTrustedWithOptions([option: true] as CFDictionary)
    }
    pasteRequested = true
    refreshSetup()
  }

  @objc private func togglePaste() {
    UserDefaults.standard.set(autoPaste, forKey: "copyOnly")
    destination = nil
    refreshSetup()
    if autoPaste && !Paste.trusted && window?.isVisible != true { showSetup() }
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
    cancel()
    return .terminateLater
  }

  @objc private func switched(_ notification: Notification) {
    guard let target = destination else { return }
    let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
    if app?.processIdentifier != target.pid { destination = nil }
  }

  @objc private func interrupt() {
    key.reset()
    cancel()
  }

  @objc private func cancel() {
    destination = nil
    generation += 1
    stop(discard: true)
  }

  private func keyChanged(_ down: Bool) {
    if !down { return stop() }
    guard !terminating else { return }
    guard microphone == .authorized else {
      badge.flash(
        "Allow microphone in VoiceDrop", symbol: "mic.slash.fill", warning: true, seconds: 3)
      return
    }
    guard hold.begin() else { return }
    generation += 1
    icon()
    badge.warm()
    key.allowEscape(true)
    let session = Capture(
      level: { [weak self] t, db, peak in
        guard let self, self.hold.isRecording else { return }
        self.badge.update(t, db, peak)
      }, finished: { [weak self] clip, error in self?.complete(clip, error) })
    capture = session
    session.start()
    destination = autoPaste && Paste.trusted ? Destination() : nil
  }

  private func clearRecordingUI() {
    key.allowEscape(false)
    icon()
  }

  private func stop(discard: Bool = false) {
    guard hold.stop(discard: discard) else { return }
    capture?.stop(discard: discard)
    clearRecordingUI()
  }

  private func complete(_ clip: Clip?, _ reason: String?) {
    let wasRecording = hold.isRecording
    let result = hold.finish(automatic: clip?.automatic == true)
    capture = nil
    if wasRecording { clearRecordingUI() }
    if result == .discard {
      if let clip { try? FileManager.default.removeItem(at: clip.url) }
      if terminating {
        NSApp.reply(toApplicationShouldTerminate: true)
      } else {
        badge.flash("Cancelled", symbol: "xmark", seconds: 1)
      }
      return
    }
    guard let clip else {
      destination = nil
      badge.flash(reason ?? "Recording unavailable", symbol: "mic.slash.fill", warning: true)
      return
    }
    last = clip.url
    defer { Clips.local.prune() }
    guard let stamp = Paste.copy(clip.url) else {
      destination = nil
      badge.flash("Saved · Check Recordings", warning: true)
      return
    }
    guard result == .paste, autoPaste, destination != nil else {
      destination = nil
      copied()
      return
    }
    pasteWhenReleased(
      clip, stamp: stamp, token: generation, since: ProcessInfo.processInfo.systemUptime)
  }

  private func copied() {
    badge.flash("Audio copied · ⌘V to paste", symbol: "doc.on.doc", seconds: 2.5)
  }

  private func pasteWhenReleased(_ clip: Clip, stamp: Int, token: Int, since: TimeInterval) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
      guard let self, self.generation == token else { return }
      let action = Paste.readiness(
        flags: CGEventSource.flagsState(.combinedSessionState),
        elapsed: ProcessInfo.processInfo.systemUptime - since)
      if action == .wait {
        self.pasteWhenReleased(clip, stamp: stamp, token: token, since: since)
        return
      }
      let target = self.destination
      self.destination = nil
      guard action == .send, self.autoPaste, Paste.trusted, let target,
        target.isCurrent(), NSPasteboard.general.changeCount == stamp,
        Paste.send(to: target.pid)
      else {
        if NSPasteboard.general.changeCount == stamp {
          self.copied()
        } else {
          self.badge.flash("Saved · Check Recordings", symbol: "folder", seconds: 2)
        }
        return
      }
      self.badge.flash("Clip ready   " + clockText(clip.seconds), seconds: 1.2)
    }
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = VoiceDrop()
app.delegate = delegate
app.run()
