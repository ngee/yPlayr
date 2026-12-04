import SwiftUI
import WebKit
import MediaPlayer

/// Wraps the official YouTube IFrame Player inside a WKWebView.
/// The player is rendered at 200x200 (YouTube's minimum) and visually scaled down.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published var position: Double = 0
    @Published var duration: Double = 0
}

@MainActor
final class PlayerController: NSObject, ObservableObject, WKScriptMessageHandler {
    @Published var queue: [Track] = [] { didSet { save() } }
    @Published var index: Int? { didSet { save() } }
    @Published var isPlaying = false
    /// Playback time lives in its own object so the 2x-per-second updates don't redraw the whole window
    /// (that used to close open menus within a second).
    let clock = PlaybackClock()
    var position: Double { get { clock.position } set { clock.position = newValue } }
    var duration: Double { get { clock.duration } set { clock.duration = newValue } }
    @Published var shuffle = false { didSet { save() } }
    @Published var repeatAll = false { didSet { save() } }
    /// Repeat one song: the current song starts again when it ends (Next still moves on).
    @Published var repeatOne: Bool = UserDefaults.standard.bool(forKey: "repeatOne") {
        didSet { UserDefaults.standard.set(repeatOne, forKey: "repeatOne") }
    }
    enum RepeatMode { case off, all, one
        var label: String { switch self { case .off: return L("Off"); case .all: return L("All songs"); case .one: return L("This song") } }
    }
    var repeatMode: RepeatMode { repeatOne ? .one : (repeatAll ? .all : .off) }
    /// Off -> repeat all -> repeat one song -> off.
    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatAll = true; repeatOne = false
        case .all: repeatAll = false; repeatOne = true
        case .one: repeatAll = false; repeatOne = false
        }
    }
    @Published var message: String?
    @Published var volume: Double = 80 {
        didSet { run("if(player)player.setVolume(\(Int(volume)))"); save() }
    }

    var isSeeking = false
    let webView: WKWebView
    private var ready = false
    private var loadedID: String?        // video currently loaded in the web player
    private var resumeAt: Double?        // position to jump to when the restored song is first played
    private var restoring = true
    private var lastSave = Date.distantPast
    private var failures = 0
    private var seekWhenPlaying: Double?   // saved position to jump to as soon as the restored song starts
    private var retriedFor: String?     // song already retried once after a YouTube error 2 / 5
    var onNotice: ((String) -> Void)?
    /// Finds more songs like the last one when the queue runs out (set by the app, which owns the API key).
    var autoFill: (@MainActor (Track) async -> [Track])?
    @Published var autoplay: Bool = UserDefaults.standard.object(forKey: "autoplay") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoplay, forKey: "autoplay") }
    }
    private var filling = false
    var onPlayed: ((Track) -> Void)?       // reports each song once it really starts (for history)
    private var lastReported: UUID?
    private var endedFor: String?
    private var pending: [String] = []

    /// Points per physical centimetre, measured from the MacBook's built-in display.
    static let pointsPerCm: CGFloat = {
        let screens = NSScreen.screens
        let builtIn = screens.first { s in
            guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
        if let s = builtIn ?? NSScreen.main,
           let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
            let mm = CGDisplayScreenSize(id)
            if mm.width > 0 { return s.frame.width / (mm.width / 10) }
        }
        return 50
    }()
    static let videoHeight: CGFloat = 2 * pointsPerCm     // 2 cm
    static let videoWidth: CGFloat = 4 * pointsPerCm      // 4 cm

    var current: Track? {
        guard let i = index, queue.indices.contains(i) else { return nil }
        return queue[i]
    }

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: .zero, configuration: cfg)
        super.init()
        cfg.userContentController.add(self, name: "yt")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        let scale = Self.videoHeight / 200
        let base = "https://localhost"   // neutral origin; youtube.com as origin makes embeds fail (error 152)
        webView.loadHTMLString(Self.html(scale: scale, origin: base), baseURL: URL(string: base))
        setupRemote()
        restore()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.save(force: true) }
        }
    }

    // MARK: Queue control

    func play(_ tracks: [Track], at i: Int) {
        queue = tracks
        index = i
        loadCurrent()
    }

    func enqueue(_ t: Track) {
        queue.append(t)
        if index == nil { index = queue.count - 1; loadCurrent() }
    }

    func moveQueue(from: IndexSet, to: Int) {
        let uid = current?.uid
        queue.move(fromOffsets: from, toOffset: to)
        index = queue.firstIndex { $0.uid == uid }
    }

    func removeFromQueue(_ offsets: IndexSet) {
        let uid = current?.uid
        let safe = offsets.filter { queue[$0].uid != uid }   // never delete the playing song
        queue.remove(atOffsets: IndexSet(safe))
        index = queue.firstIndex { $0.uid == uid }
    }

    // MARK: Sleep timer

    @Published var sleepEndsAt: Date?
    @Published var sleepAfterSongArmed = false
    private var sleepTask: Task<Void, Never>?
    var sleepActive: Bool { sleepEndsAt != nil || sleepAfterSongArmed }

    func startSleep(minutes: Int) {
        cancelSleep()
        sleepEndsAt = Date().addingTimeInterval(Double(minutes) * 60)
        sleepTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled, let self else { return }
            await self.fadeOutAndPause()
        }
    }

    func sleepAfterSong() {
        cancelSleep()
        sleepAfterSongArmed = true
    }

    func cancelSleep() {
        sleepTask?.cancel(); sleepTask = nil
        sleepEndsAt = nil; sleepAfterSongArmed = false
    }

    private func fadeOutAndPause() async {
        let v = volume
        for step in 1...10 {
            if Task.isCancelled { run("player.setVolume(\(Int(v)))"); return }
            run("player.setVolume(\(Int(v * (1 - Double(step) / 10))))")
            try? await Task.sleep(for: .milliseconds(500))
        }
        run("player.pauseVideo()")
        run("player.setVolume(\(Int(v)))")
        sleepEndsAt = nil
    }

    // MARK: Persistence (queue is saved automatically)

    private struct Saved: Codable {
        var queue: [Track]; var index: Int?; var position: Double; var duration: Double
        var shuffle: Bool; var repeatAll: Bool; var volume: Double
    }

    private static var saveURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YMusic", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("queue.json")
    }

    private func save(force: Bool = false) {
        guard !restoring else { return }
        // Position changes twice a second while playing, so write at most every 5 s.
        if !force, Date().timeIntervalSince(lastSave) < 5 { pendingSave(); return }
        lastSave = Date()
        let s = Saved(queue: queue, index: index, position: position, duration: duration,
                      shuffle: shuffle, repeatAll: repeatAll, volume: volume)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Self.saveURL, options: .atomic) }
    }

    private var saveTask: Task<Void, Never>?
    private func pendingSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.save(force: true) }
        }
    }

    private func restore() {
        defer { restoring = false }
        guard let data = try? Data(contentsOf: Self.saveURL),
              let s = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        queue = s.queue.filter(\.hasValidID)
        index = (s.index.map { s.queue.indices.contains($0) } ?? false) ? s.index : nil
        shuffle = s.shuffle; repeatAll = s.repeatAll; volume = s.volume
        if index != nil { position = s.position; duration = s.duration; resumeAt = s.position > 1 ? s.position : nil }
    }

    // MARK: Media keys / Now Playing

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.isPlaying == false { self?.togglePlay() } }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.isPlaying == true { self?.togglePlay() } }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.togglePlay() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
    }

    private func updateNowPlaying() {
        guard let t = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.channel
        ]
    }

    func playQueue(at i: Int) { index = i; loadCurrent() }

    func next() {
        guard !queue.isEmpty else { return }
        if shuffle { index = Int.random(in: 0..<queue.count) }
        else if let i = index, i + 1 < queue.count { index = i + 1 }
        else if repeatAll { index = 0 }
        else if autoplay, let fill = autoFill, let last = current { refill(after: last, using: fill); return }
        else { isPlaying = false; return }
        loadCurrent()
    }

    private func refill(after last: Track, using fill: @MainActor @escaping (Track) async -> [Track]) {
        guard !filling else { return }
        filling = true
        Task { @MainActor in
            let more = await fill(last)
            filling = false
            guard !more.isEmpty else { isPlaying = false; return }
            let start = queue.count
            queue += more
            index = start
            loadCurrent()
            onNotice?(L("Autoplay: %lld similar songs added", more.count))
        }
    }

    /// Scales the YouTube picture inside the web view (the player itself always stays 400x200).
    func setVideoHeight(_ h: CGFloat) {
        run("document.getElementById('box').style.transform='scale(\(h / 200))'")
    }

    func previous() {
        if position > 3 { seek(to: 0); return }
        guard let i = index, i > 0 else { return }
        index = i - 1
        loadCurrent()
    }

    func togglePlay() {
        guard let t = current else { return }
        if loadedID != t.id { loadCurrent(); return }      // restored song: load it now
        run(isPlaying ? "player.pauseVideo()" : "player.playVideo()")
    }

    /// Stops playback and rewinds: the next Play starts the current song again from the beginning.
    func stop() {
        guard current != nil else { return }
        run("player.stopVideo()")
        isPlaying = false
        loadedID = nil
        resumeAt = nil; seekWhenPlaying = nil
        position = 0
        save(force: true)
    }

    func seek(to s: Double) {
        if let t = current, loadedID != t.id { resumeAt = s; loadCurrent(); return }
        position = s
        run("player.seekTo(\(s), true)")
    }

    private func loadCurrent() {
        guard let t = current, t.hasValidID else { return }
        message = nil
        endedFor = nil
        position = 0; duration = 0
        // A restored song starts normally and jumps to its saved position once it is really playing
        // (a seek sent right after the load is lost, and loading with a start time stalls this web view).
        run("player.loadVideoById('\(t.id)')")
        if let r = resumeAt, r.isFinite, r > 0 { position = r; seekWhenPlaying = r } else { seekWhenPlaying = nil }
        resumeAt = nil
        loadedID = t.id
        updateNowPlaying()
    }

    // MARK: JS bridge

    private func run(_ js: String) {
        if ready { webView.evaluateJavaScript(js, completionHandler: nil) }
        else { pending.append(js) }
    }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any], let t = d["t"] as? String else { return }
        let v = d["v"] as? Int
        let cur = d["c"] as? Double
        let dur = d["d"] as? Double
        let vid = d["i"] as? String
        handle(t, v, cur, dur, vid)
    }

    private func handle(_ t: String, _ v: Int?, _ cur: Double?, _ dur: Double?, _ vid: String?) {
        // Ignore late events that belong to a song that is no longer current.
        if (t == "state" || t == "error"), let vid, !vid.isEmpty, let cur = current, vid != cur.id { return }
        switch t {
        case "ready":
            ready = true
            pending.forEach { webView.evaluateJavaScript($0, completionHandler: nil) }
            pending.removeAll()
            run("player.setVolume(\(Int(volume)))")
        case "state":
            switch v {
            case 1:
                isPlaying = true; failures = 0; retriedFor = nil
                if let r = seekWhenPlaying { seekWhenPlaying = nil; run("player.seekTo(\(r), true)") }
                if let t = current, lastReported != t.uid { lastReported = t.uid; onPlayed?(t) }
            case 2: isPlaying = false
            case 0:
                isPlaying = false
                if sleepAfterSongArmed { sleepAfterSongArmed = false }       // sleep timer: stop after this song
                else if repeatOne, current != nil { endedFor = nil; loadCurrent() }      // repeat one: play it again
                else if endedFor != current?.id { endedFor = current?.id; next() }
            default: break
            }
        case "time":
            if !isSeeking, let cur { position = cur }
            if isPlaying { save() }
            if let dur, dur > 0 { duration = dur }
        case "error":
            let code = v ?? 0
            // Error 2 (invalid parameter) / 5 (player hiccup) are usually temporary: reload the song once, silently.
            if [2, 5].contains(code), let t = current, retriedFor != t.id {
                retriedFor = t.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    guard let self, self.current?.id == t.id else { return }
                    self.run("player.loadVideoById('\(t.id)')")
                }
                return
            }
            if [100, 101, 150].contains(code), let id = current?.id { Blocklist.add(id) }   // hide it from future searches
            isPlaying = false
            message = L("Can't play “%@” (YouTube error %lld).", current?.title ?? L("track"), code)
            // 100/101/150: this video can't be embedded -> try the next, but never more than 3 in a row.
            if [100, 101, 150].contains(code), failures < 3 {
                failures += 1
                next()
            } else if failures >= 3 {
                message = L("Several tracks in a row failed (error %lld). Stopped.", code)
            }
        default: break
        }
    }

    private static func html(scale: CGFloat, origin: String) -> String {
        """
        <html><body style="margin:0;background:#000;overflow:hidden">
        <div id="box" style="width:400px;height:200px;transform:scale(\(scale));transform-origin:0 0"><div id="p"></div></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
        var player;
        function vid(){try{return player.getVideoData().video_id}catch(x){return ''}}
        function post(o){window.webkit.messageHandlers.yt.postMessage(o)}
        function onYouTubeIframeAPIReady(){
          player=new YT.Player('p',{width:400,height:200,
            playerVars:{playsinline:1,controls:0,rel:0,fs:0,disablekb:1,iv_load_policy:3,origin:'\(origin)'},
            events:{onReady:function(){post({t:'ready'})},
                    onStateChange:function(e){post({t:'state',v:e.data,i:vid()})},
                    onError:function(e){post({t:'error',v:e.data,i:vid()})}}});
          setInterval(function(){ if(player&&player.getCurrentTime){
            post({t:'time',c:player.getCurrentTime(),d:player.getDuration()})}},500);
        }
        </script></body></html>
        """
    }
}

struct PlayerWebView: NSViewRepresentable {
    let controller: PlayerController
    func makeNSView(context: Context) -> WKWebView { controller.webView }
    func updateNSView(_ v: WKWebView, context: Context) {}
}

// MARK: Lock the player's web view to YouTube's player

extension PlayerController: WKNavigationDelegate, WKUIDelegate {
    /// The page may only load its own player; the picture area can never navigate the window anywhere else.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }   // YouTube's own iframe
        let url = navigationAction.request.url
        decisionHandler(url?.host == "localhost" || url?.scheme == "about" ? .allow : .cancel)
    }

    /// No pop-up windows.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? { nil }
}
