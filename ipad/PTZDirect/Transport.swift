import Foundation
import Darwin

// All socket state, watchdog checks, and stop retries belong to one serial queue.
final class Transport {
    private let queue: DispatchQueue
    private let packetSink: (([UInt8]) -> Bool)?
    private let clock: () -> TimeInterval
    private var fd: Int32 = -1
    private var sequence: UInt32 = 0
    private var enabled = false
    private var lastMotion: TimeInterval?
    private var zoomLast = false
    private var retryUntil: TimeInterval = 0
    private var timer: DispatchSourceTimer?
    var report: ((String) -> Void)?
    init(queue: DispatchQueue = DispatchQueue(label: "PTZDirect.UDP"), packetSink: (([UInt8]) -> Bool)? = nil, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.queue = queue; self.packetSink = packetSink; self.clock = clock
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume(); self.timer = timer
    }
    deinit { timer?.cancel(); if fd >= 0 { Darwin.close(fd) } }
    private var now: TimeInterval { clock() }
    private func message(_ text: String) { DispatchQueue.main.async { [weak self] in self?.report?(text) } }
    func enable(host: String, port: UInt16, completion: @escaping (Bool) -> Void) {
        queue.async {
            self.closeSocket()
            if self.packetSink == nil {
            self.fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET); address.sin_port = port.bigEndian
            inet_pton(AF_INET, host, &address.sin_addr)
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(self.fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
            if self.fd >= 0 { _ = fcntl(self.fd, F_SETFL, O_NONBLOCK) }
            if result != 0 { self.closeSocket(); DispatchQueue.main.async { completion(false) }; self.message("Could not open camera connection. Check Wi-Fi and address."); return }
            }
            let ok = self.raw(VISCA.reset)
            self.sequence = 0; self.enabled = ok
            if !ok { self.message("Could not enable. Check Wi-Fi and Local Network access; then toggle Live on again."); self.closeSocket() }
            else { self.message("Live ON · commands enabled · camera response unverified") }
            DispatchQueue.main.async { completion(ok) }
        }
    }
    private func raw(_ bytes: [UInt8]) -> Bool {
        if let sink = packetSink { return sink(bytes) }
        guard fd >= 0 else { return false }
        let count = bytes.withUnsafeBytes { Darwin.send(fd, $0.baseAddress, $0.count, 0) }
        if count != bytes.count { message("Send failed: \(String(cString: strerror(errno))). Check Local Network permission and Wi-Fi.") }
        return count == bytes.count
    }
    private func send(_ payload: [UInt8]) { sequence &+= 1; _ = raw(VISCA.packet(payload, sequence: sequence)) }
    func motion(_ payload: [UInt8], zoom: Bool) {
        queue.async {
            guard self.enabled else { return }
            if self.lastMotion != nil && self.zoomLast != zoom { self.stops() }
            self.retryUntil = 0; self.lastMotion = self.now; self.zoomLast = zoom
            self.send(payload)
        }
    }
    func preset(_ index: Int, save: Bool) {
        queue.async {
            guard self.enabled else { return }
            self.stopNow(); self.retryUntil = 0; self.send(VISCA.preset(index, save: save))
            self.message(save ? "Preset \(index + 1) save sent" : "Preset \(index + 1) recall sent")
        }
    }
    func stop() { queue.async { if self.enabled { self.stopNow(); self.message("Stop sent · delivery unverified") } } }
    private func stops() {
        if zoomLast { send(VISCA.zoomStop); send(VISCA.panStop) }
        else { send(VISCA.panStop); send(VISCA.zoomStop) }
    }
    private func stopNow() { lastMotion = nil; retryUntil = now + 0.8; stops() }
    func disable(completion: @escaping () -> Void = {}) {
        queue.async {
            if self.enabled { self.stopNow() }
            self.enabled = false
            // Preserve the socket for final retries, even while the UI is OFF.
            self.queue.asyncAfter(deadline: .now() + 0.85) {
                if !self.enabled { self.closeSocket() }
                DispatchQueue.main.async { completion() }
            }
        }
    }
    // Called only on the transport queue; internal for deterministic watchdog checks.
    func tick() {
        if enabled, let last = lastMotion, now - last > 0.75 { stopNow(); message("Motion watchdog stopped controls") }
        if (fd >= 0 || packetSink != nil) && now < retryUntil { stops() }
    }
    private func closeSocket() {
        enabled = false; lastMotion = nil; retryUntil = 0
        if fd >= 0 { Darwin.close(fd); fd = -1 }
    }
}
