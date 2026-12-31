import CoreBluetooth
import Foundation
// saat-kadran: uploads one watch face file and exits.
// usage: saat-kadran <face.bin> <-> <log file>   (the second argument is unused, pass -)
let a = CommandLine.arguments
guard a.count > 3 else { exit(2) }
freopen(a[3], "w", stdout); setvbuf(stdout, nil, _IONBF, 0)
let t0 = Date(); func log(_ s: String) { print(String(format: "%5.1f sn  ", Date().timeIntervalSince(t0)) + s) }
let name = "M9030 ULTRA", nus = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
func crc(_ b: [UInt8]) -> UInt16 { var c: UInt16 = 0; for x in b { c ^= UInt16(x); for _ in 0..<8 { c = c & 1 == 1 ? (c >> 1) ^ 0xA001 : c >> 1 } }; return c }
func pkt(_ b: [UInt8], _ h: UInt8 = 1) -> Data { let k = crc(b); return Data([0xAB, h, UInt8(b.count >> 8), UInt8(b.count & 255), UInt8(k >> 8), UInt8(k & 255)] + b) }
let file = [UInt8](try! Data(contentsOf: URL(fileURLWithPath: a[1])))
precondition(file.count > 100 && file.count <= 0xF0000 && file[3] == 2 && file[2] <= 24)
func be(_ n: Int) -> [UInt8] { [24, 16, 8, 0].map { UInt8((n >> $0) & 255) } }
final class S: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  var c: CBCentralManager!; var hit: CBPeripheral?; var tx: CBCharacteristic?; var ok = false; var off = -1; var last = Date(); var tries = 0; var buf: [Data] = []; var pct = -1; var seen = 0
  override init() { super.init(); c = CBCentralManager(delegate: self, queue: .main) }
  func take(_ p: CBPeripheral, _ how: String) { hit = p; p.delegate = self; c.stopScan(); log("bulundu (\(how))"); c.connect(p) }
  func centralManagerDidUpdateState(_ m: CBCentralManager) {
    guard m.state == .poweredOn else { log("bluetooth hazır değil \(m.state.rawValue)"); return }
    if let p = m.retrieveConnectedPeripherals(withServices: [nus]).first(where: { $0.name == name }) { take(p, "zaten bağlı"); return }
    m.scanForPeripherals(withServices: nil)
  }
  func centralManager(_ m: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
    seen += 1; if hit == nil, p.name == name || advertisementData[CBAdvertisementDataLocalNameKey] as? String == name { take(p, "tarama, sinyal \(rssi)") }
  }
  func end(_ s: String) { log(s); if let p = hit { c.cancelPeripheralConnection(p) }; print("SON"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(self.ok ? 0 : 1) } }
  func centralManager(_ m: CBCentralManager, didConnect p: CBPeripheral) { log("bağlandı"); p.discoverServices([nus]) }
  func centralManager(_ m: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { end("bağlanamadı") }
  func peripheral(_ p: CBPeripheral, didDiscoverServices e: Error?) { for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) } }
  func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    for ch in s.characteristics ?? [] { if ch.uuid.uuidString.hasPrefix("6E400002") { tx = ch } else if ch.uuid.uuidString.hasPrefix("6E400003") { p.setNotifyValue(true, for: ch) } }
  }
  func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) { if ch.isNotifying, let tx { p.writeValue(pkt([3, 2, 0x20, 255, 255, 255, 255]), for: tx, type: .withResponse) } }
  func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
    guard let v = ch.value, v.count >= 9, let tx else { return }; let b = [UInt8](v)
    if b[0] == 0xAB, b[1] & 0x10 == 0 { p.writeValue(pkt(Array(b[6..<9]), 0x11), for: tx, type: .withoutResponse); return }
    if b[6] == 3, b[7] == 2 { log("oturum açıldı"); p.writeValue(pkt([2, 3, 0x10]), for: tx, type: .withResponse) }
    if b[6] == 2, b[7] == 3, b.count > 9, off < 0 { log("pil %\(b[9])"); if b[9] < 8 { end("pil çok az, yükleme başlatılmadı"); return }; log("yükleme başlıyor, \(file.count) bayt"); chunk(0) }
    if b[6] == 7, b[7] == 1, b.count >= 18 {
      let done = b[14..<18].reduce(0) { $0 << 8 | Int($1) }
      if b[9] != 0 { end("saat reddetti, kod 0x" + String(b[9], radix: 16)); return }
      let q = done * 10 / file.count; if q != pct { pct = q; log("%\(q * 10)") }
      if done >= file.count { ok = true; end("YÜKLENDİ"); return }
      if done > off { tries = 0; chunk(done) }
    }
  }
  func chunk(_ o: Int) {
    guard let p = hit, tx != nil else { return }; off = o; last = Date()
    let d = pkt([7, 1, 0, 0] + be(file.count) + be(o) + file[o..<min(o + 1018, file.count)]); let m = p.maximumWriteValueLength(for: .withoutResponse); var i = 0
    while i < d.count { let e = min(i + m, d.count); buf.append(d.subdata(in: i..<e)); i = e }; pump()
  }
  func pump() { guard let p = hit, let tx else { return }; while !buf.isEmpty, p.canSendWriteWithoutResponse { p.writeValue(buf.removeFirst(), for: tx, type: .withoutResponse) } }
  func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { pump() }
  func centralManager(_ m: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { if !ok { log("bağlantı koptu, konum \(off)"); print("SON"); exit(1) } }
  func tick() { if off >= 0, !ok, Date().timeIntervalSince(last) > 4 { tries += 1; if tries > 3 { end("cevap kesildi, konum \(off)"); return }; log("yineleniyor \(off)"); buf = []; chunk(off) } 
  }
}
let s = S()
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in s.tick() }
DispatchQueue.main.asyncAfter(deadline: .now() + 35) { if s.off < 0 { s.end("saat görünmedi, görülen cihaz \(s.seen)") } }
RunLoop.main.run()
