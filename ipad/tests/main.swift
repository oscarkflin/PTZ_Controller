import Foundation
func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
    if !condition() { fatalError("FAIL: \(name)") }
    print("PASS: \(name)")
}
expect(VISCA.reset == [2,0,0,1,0,0,0,0,1], "Sony session reset")
expect(VISCA.move(x: -1, y: -1, speed: 24) == [0x81,1,6,1,24,23,1,1,255], "maximum pan and tilt speed")
expect(VISCA.zoom(direction: 1, speed: 0) == [0x81,1,4,7,0x20,255], "zoom zero remains movement")
expect(VISCA.zoom(direction: -1, speed: 7) == [0x81,1,4,7,0x37,255], "wide maximum speed")
expect(VISCA.preset(0, save: false) == [0x81,1,4,0x3f,2,0,255], "first preset memory index")
expect(VISCA.preset(5, save: true) == [0x81,1,4,0x3f,1,5,255], "sixth preset save")
expect(VISCA.packet([0x81,255], sequence: 0x12345678) == [1,0,0,2,0x12,0x34,0x56,0x78,0x81,255], "network byte order header")
expect(VISCA.validHost("192.168.4.37") && VISCA.validHost("10.0.0.2") && VISCA.validHost("172.16.0.1"), "private addresses")
expect(!VISCA.validHost("8.8.8.8") && !VISCA.validHost("192.168.1.999") && !VISCA.validHost("192.168..1") && !VISCA.validHost("192.168.1.255"), "invalid and public addresses rejected")
let queue = DispatchQueue(label: "PTZ.test")
var packets: [[UInt8]] = []
var time: TimeInterval = 100
let engine = Transport(queue: queue, packetSink: { packets.append($0); return true }, clock: { time })
func drain() { queue.sync {} }
func payloads() -> [[UInt8]] { queue.sync { packets.map { Array($0.dropFirst(8)) } } }
func clear() { queue.sync { packets.removeAll() } }
engine.motion(VISCA.zoom(direction: 1, speed: 3), zoom: true); drain()
expect(payloads().isEmpty, "Live starts OFF")
engine.enable(host: "192.168.4.37", port: 52381) { _ in }; drain()
expect(queue.sync { packets == [VISCA.reset] }, "enable sends reset without acknowledgement")
clear(); engine.motion(VISCA.zoom(direction: 1, speed: 3), zoom: true); drain()
expect(queue.sync { packets.first?[7] == 1 }, "first command sequence is one")
clear(); queue.sync { time = 100.76; engine.tick() }
expect(Array(payloads().prefix(2)) == [VISCA.zoomStop, VISCA.panStop], "watchdog stops active axis first and both axes")
clear(); queue.sync { time = 100.9; engine.tick() }
expect(!payloads().isEmpty, "stops retry after watchdog")
clear(); engine.motion(VISCA.move(x: 1, y: 0, speed: 3), zoom: false); drain()
queue.sync { time = 101; engine.tick() }
expect(payloads().count == 1, "new motion cancels stop retries")
clear(); engine.motion(VISCA.zoom(direction: -1, speed: 3), zoom: true); drain()
expect(payloads() == [VISCA.panStop, VISCA.zoomStop, VISCA.zoom(direction: -1, speed: 3)], "axis switch stops previous motion")
clear(); engine.stop(); drain()
expect(Array(payloads().prefix(2)) == [VISCA.zoomStop, VISCA.panStop], "release sends both stops immediately")
clear(); engine.preset(2, save: false); drain(); queue.sync { time = 101.1; engine.tick() }
expect(payloads().last == VISCA.preset(2, save: false), "stop retries do not interrupt recalled preset")
clear(); engine.disable(); drain(); engine.motion(VISCA.zoom(direction: 1, speed: 3), zoom: true); drain()
expect(!payloads().contains(VISCA.zoom(direction: 1, speed: 3)), "Live OFF gates motion")
clear(); queue.sync { time = 101.2; engine.tick() }
expect(payloads().contains(VISCA.panStop) && payloads().contains(VISCA.zoomStop), "final stop retries survive Live OFF")
engine.enable(host: "192.168.4.37", port: 52381) { _ in }; drain(); clear()
engine.motion(VISCA.move(x: 0, y: -1, speed: 1), zoom: false); drain()
expect(queue.sync { packets.first?[7] == 1 }, "re-enable resets sequence")
print("All native protocol and motion checks passed")
