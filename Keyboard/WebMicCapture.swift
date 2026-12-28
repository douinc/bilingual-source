// Adapted from OpenWhispr's keyboard (WebAudioCapture.swift, MIT, Copyright (c) 2026 Gizmo
// Labs Inc.), which adapted it from https://github.com/stephancill/ios-keyboard-dictation
// (MIT, Copyright (c) 2026 Stephan Cilliers). See THIRD_PARTY_NOTICES.md.

import UIKit
import WebKit

/// Records the microphone from inside the keyboard by running `getUserMedia` in a hidden
/// `WKWebView`: a keyboard extension is refused native recording, but WebKit records in its
/// own processes. Hands out 16 kHz mono samples. Main thread only.
@MainActor
final class WebMicCapture: NSObject {
    /// Real audio is arriving.
    var onStarted: (() -> Void)?
    /// Samples in -1...1 and their level (RMS).
    var onAudio: (([Float], Float) -> Void)?
    /// The recording ended by itself, with the reason.
    var onFailed: ((String) -> Void)?

    private weak var container: UIView?
    private var webView: WKWebView?
    private var isReady = false
    private var isCapturing = false
    private var startWhenReady = false
    private var captureID = 0
    private var heartbeat: Timer?

    /// The web view must be in the keyboard's view hierarchy for WebKit to record. It is
    /// made on the first start, so a keyboard that never dictates this way never loads WebKit.
    func attach(to view: UIView) {
        container = view
        if let webView, webView.superview !== view {
            webView.removeFromSuperview()
            view.insertSubview(webView, at: 0)
        }
    }

    /// Makes the web view and loads its page ahead of the first recording; the microphone
    /// stays off.
    func prepare() {
        guard webView == nil, let container else { return }
        container.insertSubview(makeWebView(), at: 0)
    }

    func start() {
        guard !isCapturing else { return }
        prepare()
        guard webView != nil else {
            onFailed?("not attached")
            return
        }
        isCapturing = true
        if isReady { begin() } else { startWhenReady = true }
    }

    func stop() {
        startWhenReady = false
        guard isCapturing else { return }
        end()
        webView?.evaluateJavaScript("if (window.stopCapture) stopCapture(); 0", completionHandler: nil)
    }

    /// Stops and throws the web view away, so a stuck WebKit audio session cannot spoil the
    /// next recording.
    func reset() {
        end()
        guard let webView else { return }
        webView.evaluateJavaScript("if (window.stopCapture) stopCapture(); 0", completionHandler: nil)
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "capture")
        webView.uiDelegate = nil
        webView.navigationDelegate = nil
        webView.removeFromSuperview()
        self.webView = nil
        isReady = false
    }

    private func end() {
        heartbeat?.invalidate()
        heartbeat = nil
        isCapturing = false
        startWhenReady = false
        // Whatever the finished recording still sends is dropped.
        captureID += 1
    }

    private func makeWebView() -> WKWebView {
        let handler = WeakMessageHandler()
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(handler, name: "capture")
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        handler.target = self
        webView.uiDelegate = self
        webView.navigationDelegate = self
        // In the window and (barely) visible: WebKit throttles a web view it takes for hidden.
        webView.alpha = 0.01
        webView.isUserInteractionEnabled = false
        webView.accessibilityElementsHidden = true
        self.webView = webView
        isReady = false
        // getUserMedia needs a secure context; the https address is never fetched.
        webView.loadHTMLString(Self.page, baseURL: URL(string: "https://keyboard-dictation.invalid/"))
        return webView
    }

    private func begin() {
        startWhenReady = false
        captureID += 1
        let id = captureID
        heartbeat?.invalidate()
        // The page stops the microphone by itself when the keyboard stops calling in.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.webView?.evaluateJavaScript("captureHeartbeat(); 0", completionHandler: nil)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
        webView?.evaluateJavaScript("startCapture({ id: \(id) }); 0") { [weak self] _, error in
            guard let error else { return }
            MainActor.assumeIsolated {
                guard let self, self.isCapturing, self.captureID == id else { return }
                self.fail("script: \(error.localizedDescription)")
            }
        }
    }

    private func fail(_ reason: String) {
        guard isCapturing else { return }
        reset()
        onFailed?(reason)
    }

    fileprivate func handle(_ body: Any, from webView: WKWebView?) {
        guard webView === self.webView, let message = body as? [String: Any],
            let type = message["type"] as? String
        else { return }
        if type == "ready" {
            isReady = true
            if startWhenReady, isCapturing { begin() }
            return
        }
        guard isCapturing, (message["id"] as? NSNumber)?.intValue == captureID else { return }
        switch type {
        case "started":
            onStarted?()
        case "audio":
            guard let base64 = message["data"] as? String, let data = Data(base64Encoded: base64) else { return }
            let samples = data.withUnsafeBytes { raw in
                raw.bindMemory(to: Int16.self).map { Float($0) / 32767 }
            }
            onAudio?(samples, (message["rms"] as? NSNumber)?.floatValue ?? 0)
        case "interrupted", "failed":
            fail("\(type): \(message["reason"] as? String ?? "unknown")")
        default:
            break
        }
    }

    private static let page = """
        <!doctype html><html><body><script>
        const targetRate = 16000;
        const post = message => window.webkit?.messageHandlers?.capture?.postMessage(message);
        const encode = samples => {
          const bytes = new Uint8Array(samples.buffer, 0, samples.length * 2);
          let binary = '';
          for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
          return btoa(binary);
        };
        let lastHeartbeat = performance.now();
        window.captureHeartbeat = () => { lastHeartbeat = performance.now(); };
        let stopCapture = () => {};
        window.stopCapture = () => stopCapture();
        window.startCapture = async (options = {}) => {
          stopCapture();
          const id = options.id ?? 0;
          let stopping = false, pending = false, started = false;
          let lastLiveAudio = 0, lastAudioCallback = 0, graphStartedAt = 0;
          let stream, track, context, source, processor, sink, watchdog;
          const cleanup = () => {
            if (stopping) return;
            stopping = true;
            clearInterval(watchdog);
            if (track) track.onended = null;
            if (context) context.onstatechange = null;
            if (processor) { processor.onaudioprocess = null; try { processor.disconnect(); } catch (_) {} }
            try { source?.disconnect(); } catch (_) {}
            try { sink?.disconnect(); } catch (_) {}
            stream?.getTracks().forEach(t => t.stop());
            if (pending) return;
            if (context) context.close().catch(() => {});
          };
          const interrupted = reason => {
            if (stopping) return;
            cleanup();
            post({ type: started ? 'interrupted' : 'failed', id, reason });
          };
          stopCapture = cleanup;
          try {
            pending = true;
            stream = await navigator.mediaDevices.getUserMedia({
              audio: { channelCount: 1, echoCancellation: false, noiseSuppression: false, autoGainControl: false },
            });
            pending = false;
            if (stopping) { stream.getTracks().forEach(t => t.stop()); return; }
            track = stream.getAudioTracks()[0];
            if (!track || track.readyState !== 'live') { interrupted('track-not-live'); return; }
            track.onended = () => interrupted('track-ended');
            context = new AudioContext({ latencyHint: 'interactive' });
            await context.resume();
            if (stopping) return;
            if (context.state !== 'running') { interrupted('context-' + context.state); return; }
            processor = context.createScriptProcessor(1024, 1, 1);
            sink = context.createGain();
            sink.gain.value = 0;
            processor.connect(sink);
            sink.connect(context.destination);
            source = context.createMediaStreamSource(stream);
            source.connect(processor);
            context.onstatechange = () => { if (context.state !== 'running') interrupted('context-' + context.state); };
            const graphNow = performance.now();
            lastHeartbeat = graphNow;
            lastAudioCallback = graphNow;
            graphStartedAt = graphNow;
            // Stops the microphone if the keyboard stops calling in, and gives up on a
            // session that is muted or stalled. Generous, since a pass of the model takes
            // every core for a moment: a dictation cut short by a hiccup is worse than a
            // microphone left on a few seconds longer behind a keyboard that is gone.
            watchdog = setInterval(() => {
              const now = performance.now();
              if (now - lastHeartbeat > 5000) {
                interrupted('heartbeat-expired');
              } else if (started) {
                if (now - lastAudioCallback > 4000) interrupted('audio-stalled');
                else if (now - lastLiveAudio > 8000) interrupted('zero-audio');
              } else if (now - graphStartedAt > 2500) {
                interrupted(track.muted ? 'track-muted' : 'zero-audio');
              }
            }, 250);
            const step = context.sampleRate / targetRate;
            let position = 0, sum = 0, count = 0;
            processor.onaudioprocess = event => {
              if (stopping) return;
              const now = performance.now();
              lastAudioCallback = now;
              const input = event.inputBuffer.getChannelData(0);
              const muted = Boolean(track.muted);
              let energy = 0;
              if (!muted) { for (let i = 0; i < input.length; i++) energy += input[i] * input[i]; }
              const isLive = !muted && energy > 0;
              // A stuck session gives all-zero buffers: only real audio counts as started.
              if (!started) {
                if (!isLive) return;
                started = true;
                lastLiveAudio = now;
                post({ type: 'started', id, sampleRate: context.sampleRate });
              } else if (isLive) {
                lastLiveAudio = now;
              }
              const output = new Int16Array(Math.ceil(input.length / step) + 1);
              let written = 0;
              for (let i = 0; i < input.length; i++) {
                const sample = muted ? 0 : input[i];
                sum += sample; count += 1; position += 1;
                if (position >= step) {
                  position -= step;
                  output[written++] = Math.max(-1, Math.min(1, sum / count)) * 32767;
                  sum = 0; count = 0;
                }
              }
              if (written > 0) {
                post({ type: 'audio', id, data: encode(output.subarray(0, written)), rms: isLive ? Math.sqrt(energy / input.length) : 0 });
              }
            };
          } catch (error) {
            pending = false;
            if (stopping) return;
            cleanup();
            post({ type: 'failed', id, reason: (error?.name ?? 'Error') + ': ' + (error?.message ?? String(error)) });
          }
        };
        post({ type: 'ready' });
        </script></body></html>
        """
}

extension WebMicCapture: WKUIDelegate, WKNavigationDelegate {
    // The app's own microphone permission still applies; this only skips WebKit's own question.
    func webView(
        _ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(webView === self.webView && type == .microphone ? .grant : .deny)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === self.webView else { return }
        fail("web content process ended")
    }
}

/// Breaks the retain cycle between `WKUserContentController` and its handler.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WebMicCapture?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handle(message.body, from: message.webView) }
    }
}
