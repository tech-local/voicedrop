import Foundation
import Security

struct Transcript: Equatable {
  let text: String
  let model: String
}

struct TranscriptFailure: Error, Equatable {
  let message: String
  static let unavailable = Self(message: "Transcription unavailable")

  static func from(_ code: String) -> Self {
    if code.contains("quota") { return Self(message: "ElevenLabs credits used up") }
    if code.contains("auth") || code.contains("api_key") || code.contains("permission") {
      return Self(message: "Check your ElevenLabs key")
    }
    return unavailable
  }
}

// The user's own key. It stays in the login keychain and is never logged.
enum KeyStore {
  private static let item: [CFString: Any] = [
    kSecClass: kSecClassGenericPassword, kSecAttrAccount: "elevenlabs",
    kSecAttrService: "co.za.techlocal.voicedrop.transcription",
  ]

  static func read() -> String? {
    var query = item
    query[kSecReturnData] = true
    var found: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
      let data = found as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty
    else { return nil }
    return key
  }

  static func save(_ key: String) -> Bool {
    let value = [kSecValueData: Data(key.utf8)] as CFDictionary
    let status = SecItemUpdate(item as CFDictionary, value)
    guard status == errSecItemNotFound else { return status == errSecSuccess }
    var new = item
    new[kSecValueData] = Data(key.utf8)
    return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
  }

  static func remove() -> Bool {
    [errSecSuccess, errSecItemNotFound].contains(SecItemDelete(item as CFDictionary))
  }
}

// The live protocol without a network, so ordering and commits can be tested offline.
struct LiveSession {
  static let second = StreamRecorder.rate * 2
  static let chunk = second / 10
  private var audio = Data()
  private var ready = false
  private var released = false
  private var closed = false
  private var sinceCommit = 0
  private var silence = 0
  private var expected = 0
  private var parts: [String] = []
  private var interim = ""
  var preview: String? {
    let text = (parts + [interim]).filter { !$0.isEmpty }.joined(separator: " ")
    return text.isEmpty ? nil : text
  }
  private(set) var result: Result<String, TranscriptFailure>?

  mutating func add(_ pcm: Data) -> [String] {
    guard !released, result == nil else { return [] }
    audio.append(pcm)
    return flush()
  }

  mutating func finish() -> [String] {
    released = true
    return flush()
  }

  mutating func fail(_ failure: TranscriptFailure) {
    if result == nil { result = .failure(failure) }
  }

  mutating func receive(_ message: String) -> [String] {
    guard result == nil,
      let body = try? JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any],
      let type = body["message_type"] as? String
    else { return [] }
    if body["error"] != nil {
      fail(.from(type))
    } else if type == "session_started" {
      ready = true
      return flush()
    } else if type == "partial_transcript" {
      interim = (body["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    } else if type == "committed_transcript" {
      interim = ""
      let text = (body["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      parts.append(text)
      if closed && parts.count >= expected {
        result = .success(parts.filter { !$0.isEmpty }.joined(separator: " "))
      }
    }
    return []
  }

  private mutating func flush() -> [String] {
    guard ready, !closed, result == nil else { return [] }
    if released {
      // The last message carries the commit, so it always needs some audio.
      let extra = audio.count % Self.chunk
      if audio.isEmpty || extra > 0 { audio.append(Data(count: Self.chunk - extra)) }
      // Give the final commit at least half a second. The service can refuse a tiny one.
      let missing = Self.second / 2 - sinceCommit - audio.count
      if missing > 0 { audio.append(Data(count: missing)) }
    }
    var out: [String] = []
    while audio.count >= Self.chunk {
      let piece = Data(audio.prefix(Self.chunk))
      audio = Data(audio.dropFirst(Self.chunk))
      sinceCommit += piece.count
      let last = released && audio.isEmpty
      silence = Self.quiet(piece) ? silence + 1 : 0
      // Long notes: commit in a pause after 20 seconds. The service picks its own point at 36.
      let pause = sinceCommit >= 20 * Self.second && silence >= 4
      let commit = last || pause || sinceCommit >= 33 * Self.second
      if commit {
        expected += 1
        sinceCommit = 0
      }
      closed = last
      out.append(Self.encode(piece, commit: commit))
    }
    return out
  }

  static func quiet(_ pcm: Data) -> Bool {
    pcm.withUnsafeBytes { raw in
      raw.bindMemory(to: Int16.self).allSatisfy { abs(Int($0)) < 400 }
    }
  }

  private static func encode(_ pcm: Data, commit: Bool) -> String {
    let message: [String: Any] = [
      "message_type": "input_audio_chunk", "audio_base_64": pcm.base64EncodedString(),
      "sample_rate": StreamRecorder.rate, "commit": commit,
    ]
    return String(decoding: try! JSONSerialization.data(withJSONObject: message), as: UTF8.self)
  }
}

// Streams while the shortcut is held. If that fails, sends the finished clip once instead.
final class Transcriber: SpeechStream {
  static let live = "scribe_v3_live"
  static let batch = "scribe_v3"
  static let endpoint = URL(string: "wss://api.elevenlabs.io/v1/speech-to-text/realtime")!
  private let queue = DispatchQueue(
    label: "co.za.techlocal.voicedrop.transcribe", qos: .userInitiated)
  private let http = URLSession(configuration: .ephemeral)
  private var socket: URLSessionWebSocketTask?
  private let lock = NSLock()
  private var preview: String?
  var partial: String? { lock.withLock { preview } }
  private let key: String
  private let terms: [String]
  private var session = LiveSession()
  private var clip: URL?
  private var done: ((Result<Transcript, TranscriptFailure>) -> Void)?
  private var fallback = false

  init(key: String, terms: [String]) {
    self.key = key
    self.terms = terms
  }

  func start() {
    queue.async { [self] in
      guard socket == nil, session.result == nil else { return }
      var request = URLRequest(url: Self.address(Self.endpoint, terms: terms))
      request.setValue(key, forHTTPHeaderField: "xi-api-key")
      socket = http.webSocketTask(with: request)
      socket?.resume()
      listen()
    }
  }

  static func address(_ endpoint: URL, terms: [String]) -> URL {
    var parts = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
    parts.queryItems =
      [
        URLQueryItem(name: "model_id", value: live),
        URLQueryItem(name: "audio_format", value: "pcm_\(StreamRecorder.rate)"),
        URLQueryItem(name: "commit_strategy", value: "manual"),
      ] + terms.map { URLQueryItem(name: "keyterms", value: $0) }
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(
      of: "+", with: "%2B")
    return parts.url!
  }

  func add(_ pcm: Data) {
    queue.async { [self] in send(session.add(pcm)) }
  }

  // Calls back once on the main thread.
  func finish(
    clip: URL,
    done: @escaping (Result<Transcript, TranscriptFailure>) -> Void
  ) {
    queue.async { [self] in
      self.clip = clip
      self.done = done
      guard socket != nil else {
        fallback = true
        return upload(clip)
      }
      send(session.finish())
      settle()
    }
    queue.asyncAfter(deadline: .now() + 2.5) { [weak self] in
      self?.session.fail(.unavailable)
      self?.settle()
    }
  }

  func cancel() {
    queue.async { [self] in
      done = nil
      session.fail(.unavailable)
      http.invalidateAndCancel()
    }
  }

  private func send(_ messages: [String]) {
    for message in messages {
      socket?.send(.string(message)) { [weak self] error in
        if error != nil { self?.drop() }
      }
    }
  }

  private func drop() {
    queue.async { [weak self] in
      self?.session.fail(.unavailable)
      self?.settle()
    }
  }

  private func listen() {
    socket?.receive { [weak self] result in
      guard case .success(let message) = result else {
        self?.drop()
        return
      }
      self?.queue.async { [weak self] in
        guard let self else { return }
        if case .string(let text) = message {
          self.send(self.session.receive(text))
          let preview = self.session.preview
          self.lock.withLock { self.preview = preview }
        }
        self.settle()
        if self.session.result == nil { self.listen() }
      }
    }
  }

  private func settle() {
    guard done != nil, !fallback, let clip, let result = session.result else { return }
    if case .success(let text) = result, !text.isEmpty {
      complete(.success(Transcript(text: text, model: Self.live)))
    } else {
      fallback = true
      upload(clip)
    }
  }

  private func complete(_ result: Result<Transcript, TranscriptFailure>) {
    guard let done else { return }
    self.done = nil
    http.invalidateAndCancel()
    DispatchQueue.main.async { done(result) }
  }

  private func upload(_ clip: URL) {
    guard let audio = try? Data(contentsOf: clip) else { return complete(.failure(.unavailable)) }
    let boundary = "VoiceDrop-" + UUID().uuidString
    var body = Data()
    let fields =
      [("model_id", Self.batch), ("tag_audio_events", "false"), ("no_verbatim", "true")]
      + terms.map { ("keyterms", $0) }
    for (name, value) in fields {
      body.append(
        Data(
          "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
            .utf8))
    }
    body.append(
      Data(
        ("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"clip.m4a\"\r\n"
          + "Content-Type: audio/mp4\r\n\r\n").utf8))
    body.append(audio)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    var request = URLRequest(url: URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!)
    request.httpMethod = "POST"
    request.timeoutInterval = 12
    request.setValue(key, forHTTPHeaderField: "xi-api-key")
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    http.uploadTask(with: request, from: body) { [weak self] data, response, _ in
      let result = Self.read(data, status: (response as? HTTPURLResponse)?.statusCode)
      self?.queue.async { [weak self] in self?.complete(result) }
    }.resume()
  }

  static func read(_ data: Data?, status: Int?) -> Result<Transcript, TranscriptFailure> {
    guard let data, let status,
      let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return .failure(.unavailable) }
    guard status == 200, let text = body["text"] as? String else {
      let detail = body["detail"] as? [String: Any]
      let code = detail?["status"] as? String ?? (status == 401 ? "auth" : "")
      return .failure(.from(code))
    }
    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return clean.isEmpty
      ? .failure(TranscriptFailure(message: "No words heard"))
      : .success(Transcript(text: clean, model: batch))
  }
}
