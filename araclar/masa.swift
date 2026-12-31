// saat-masa: turns a Havit M9030 Ultra on the desk into a Claude Code status display and a small Mac remote.
//   saat-masa [log file]        runs and stays connected to the watch (quit the app to stop)
//   saat-masa --kuru <seconds>  dry run: never touches Bluetooth, prints what it would send
// Claude's state comes from the caps-isik session folder, the project name from Claude Code's own session log.
// Both are only read. Deploys are only read through `gh`; no button ever starts one.
// The state is also drawn as a watch face: kadranlar/terminal.py renders it, it is uploaded over the open connection (about 2 s).
// Deploys to watch: ~/Library/Application Support/saat-masa/yayinlar.txt (repo | workflow | name on the watch)
// Code comments are in Turkish. README.md has a small glossary, docs/PROTOCOL.md explains the bytes in English.
import AppKit
import CoreBluetooth

let args = Array(CommandLine.arguments.dropFirst())
let kuru = args.first == "--kuru"
if !kuru, let g = args.first { freopen(g, "a", stdout) }
setvbuf(stdout, nil, _IONBF, 0)
let saatBicimi: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f }()
func log(_ s: String) { print("\(saatBicimi.string(from: Date()))  \(s)") }

// MARK: - Saatin dili

let saatAdi = "M9030 ULTRA"
let nus = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
func crc(_ b: [UInt8]) -> UInt16 {
  var c: UInt16 = 0
  for x in b { c ^= UInt16(x); for _ in 0..<8 { c = c & 1 == 1 ? (c >> 1) ^ 0xA001 : c >> 1 } }
  return c
}
func paket(_ b: [UInt8], _ bayrak: UInt8 = 1) -> [UInt8] {
  let k = crc(b)
  return [0xAB, bayrak, UInt8(b.count >> 8), UInt8(b.count & 255), UInt8(k >> 8), UInt8(k & 255)] + b
}
/// UTF-8 harfi ortadan bölmeden en çok n bayta keser.
func kes(_ s: String, _ n: Int) -> [UInt8] {
  var r: [UInt8] = []
  for c in s { let u = Array(String(c).utf8); if r.count + u.count > n { break }; r += u }
  return r
}
func alan(_ s: String, _ n: Int) -> [UInt8] { let u = kes(s, n - 1); return u + [UInt8](repeating: 0, count: n - u.count) }
func muzik(_ varlik: UInt8, _ ozellik: UInt8, _ s: String) -> [UInt8] { [4, 2, 0, varlik, ozellik] + kes(s, 120) }
func bildirim(_ baslik: String, _ metin: String) -> [UInt8] {
  let d = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
  let zaman = [d.year! - 2000, d.month!, d.day!, d.hour!, d.minute!, d.second!].map { UInt8($0) }
  return [4, 1, 0, 127] + zaman + alan("com.whatsapp", 32) + alan(baslik, 32) + kes(metin, 250)
}

// MARK: - Claude oturumları

enum Durum: String { case waiting, done, working }
struct Oturum { var durum: Durum; var beri: Date; var isBasi: Date?; var haberVerildi: Bool }
let ortam = ProcessInfo.processInfo.environment
let ev = FileManager.default.homeDirectoryForCurrentUser
let capsIsik = ortam["CAPS_ISIK_DIR"].map { URL(fileURLWithPath: $0) } ?? ev.appendingPathComponent("Library/Application Support/caps-isik")
let kayitlar = ortam["SAAT_KAYIT_DIR"].map { URL(fileURLWithPath: $0) } ?? ev.appendingPathComponent(".claude/projects")
/// caps-isik eski dosyaları ancak kendisi çalışırken siler; takılı kalmış durumu burada da eleriz.
let omur: [Durum: Double] = [.working: 15 * 60, .waiting: 60 * 60, .done: 60 * 60]

func durumlariOku() -> [String: Durum] {
  let k = capsIsik.appendingPathComponent("sessions")
  let dosyalar = (try? FileManager.default.contentsOfDirectory(at: k, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
  var r: [String: Durum] = [:]
  for u in dosyalar {
    guard let m = try? String(contentsOf: u, encoding: .utf8), let d = Durum(rawValue: m.trimmingCharacters(in: .whitespacesAndNewlines)),
          let t = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date,
          Date().timeIntervalSince(t) < omur[d]! else { continue }
    r[u.lastPathComponent] = d
  }
  return r
}

/// Oturumun çalıştığı klasörden kısa bir ad çıkarır. Yalnız kaydın başındaki "cwd" alanına bakılır.
var adlar: [String: String] = [:], adYok: [String: Date] = [:]
func projeAdi(_ id: String) -> String {
  if let a = adlar[id] { return a }
  if let t = adYok[id], Date().timeIntervalSince(t) < 10 { return "Claude" }
  let klasorler = (try? FileManager.default.contentsOfDirectory(at: kayitlar, includingPropertiesForKeys: nil)) ?? []
  for k in klasorler {
    guard let h = try? FileHandle(forReadingFrom: k.appendingPathComponent(id + ".jsonl")) else { continue }
    defer { try? h.close() }
    guard let d = try? h.read(upToCount: 4 << 20) else { continue }
    let m = String(decoding: d, as: UTF8.self)
    guard let a = m.range(of: "\"cwd\":\""), let b = m.range(of: "\"", range: a.upperBound..<m.endIndex) else { continue }
    adlar[id] = kisaAd(String(m[a.upperBound..<b.lowerBound]))
    return adlar[id]!
  }
  adYok[id] = Date()   // kayıt henüz yazılmamış olabilir; 10 sn sonra yeniden bakılır
  return "Claude"
}
func kisaAd(_ yol: String) -> String {
  if yol.contains("/scratch-workspaces/") { return "Claude" }
  let kok = yol.components(separatedBy: "/.claude/worktrees/")[0]
  let ad = (kok as NSString).lastPathComponent
  return ad.isEmpty || ad == NSUserName() ? "Claude" : ad
}

// MARK: - Yayınlar

struct Yayin { let depo, akis, ad: String }
struct Kosu: Decodable { let databaseId: Int; let status: String; let conclusion: String?; let startedAt, updatedAt: Date; let url: String }
let ayarKlasoru = ortam["SAAT_AYAR_DIR"].map { URL(fileURLWithPath: $0) } ?? ev.appendingPathComponent("Library/Application Support/saat-masa")
func yayinlariOku() -> [Yayin] {
  let m = (try? String(contentsOf: ayarKlasoru.appendingPathComponent("yayinlar.txt"), encoding: .utf8)) ?? ""
  return m.split(separator: "\n").compactMap { satir in
    let p = satir.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    return satir.hasPrefix("#") || p.count != 3 ? nil : Yayin(depo: p[0], akis: p[1], ad: p[2])
  }
}
func sure(_ sn: Double) -> String { let n = max(0, Int(sn)); return "\(n / 60):" + String(format: "%02d", n % 60) }

/// Tek deponun son koşularını arka planda okur, sonucu ana kuyrukta işler.
final class YayinIzleyici {
  let y: Yayin
  private(set) var suren: Kosu?
  private var gorulen: [Int: String]?      // ilk okumada dolar; eski yayınlar haber sayılmaz
  private var sonBasari = Date.distantPast, sonDeneme = Date.distantPast, okunuyor = false, hataYazildi = false, kuyrukHaberi: Int?, sonKosan = Date.distantPast
  let haber: (Yayin, Kosu, String) -> Void
  init(_ y: Yayin, haber: @escaping (Yayin, Kosu, String) -> Void) { self.y = y; self.haber = haber }

  func bak() {
    if suren != nil, Date().timeIntervalSince(sonBasari) > 180 { suren = nil }   // ağ yoksa eski bilgiyi gösterme
    guard !okunuyor, Date().timeIntervalSince(sonDeneme) >= (suren == nil ? 30 : 10) * hiz else { return }
    okunuyor = true; sonDeneme = Date()
    DispatchQueue.global(qos: .utility).async {
      let (d, hata) = YayinIzleyici.gh(["run", "list", "-R", self.y.depo, "-w", self.y.akis, "-L", "5", "--json", "databaseId,status,conclusion,startedAt,updatedAt,url"])
      let c = JSONDecoder(); c.dateDecodingStrategy = .iso8601
      let k = d.flatMap { try? c.decode([Kosu].self, from: $0) }
      DispatchQueue.main.async { self.okunuyor = false; self.isle(k, hata) }
    }
  }
  private func isle(_ k: [Kosu]?, _ hata: String) {
    guard let k else { if !hataYazildi { log("\(y.ad) okunamadı: \(hata)"); hataYazildi = true }; return }
    hataYazildi = false; sonBasari = Date()
    if let g = gorulen {
      for x in k.reversed() where x.status == "completed" && g[x.databaseId] != "completed"
        && (g[x.databaseId] != nil || Date().timeIntervalSince(x.updatedAt) < 15 * 60) {
        haber(y, x, x.conclusion ?? "")
      }
    }
    gorulen = Dictionary(k.map { ($0.databaseId, $0.status) }, uniquingKeysWith: { a, _ in a })
    let acik = k.filter { $0.status != "completed" }
    suren = acik.first { $0.status == "in_progress" } ?? acik.last   // gerçekten koşan, yoksa en eski bekleyen
    if suren?.status == "in_progress" { sonKosan = Date() }
    if let s = suren, s.status != "in_progress", Date().timeIntervalSince(max(s.startedAt, sonKosan)) > 300, kuyrukHaberi != s.databaseId {
      kuyrukHaberi = s.databaseId; haber(y, s, "kuyruk")
    }
  }
  static func gh(_ a: [String]) -> (Data?, String) {
    let yol = ortam["SAAT_GH"] ?? ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].first { FileManager.default.isExecutableFile(atPath: $0) }
    guard let yol else { return (nil, "gh kurulu değil") }
    let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: yol); p.arguments = a
    p.standardOutput = o; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (nil, error.localizedDescription) }
    let bekci = DispatchWorkItem { if p.isRunning { p.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: bekci)
    let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); bekci.cancel()
    return p.terminationStatus == 0 ? (d, "yanıt anlaşılamadı") : (nil, "gh çıkış kodu \(p.terminationStatus)")
  }
}
let hiz = ortam["SAAT_HIZ"].flatMap(Double.init) ?? 1   // yalnız deneme için: 0.1 = on kat sık bak

// MARK: - Ekran

/// Müzik ekranında görünecekler. `basi` doluysa "çalıyor" deriz ki saat süreyi kendisi saysın.
struct Ekran: Equatable { var ust, alt: String; var basi: Date?; var sayfa: String? }
func paketler(_ e: Ekran) -> [[UInt8]] {
  let gecen = e.basi.map { max(0, Int(Date().timeIntervalSince($0))) }
  return [muzik(2, 2, e.ust), muzik(2, 0, e.alt), muzik(2, 1, " "), muzik(2, 3, "3600"),
          muzik(0, 1, gecen.map { "1,1.0,,\($0)" } ?? "0,0.0,,0")]
}

/// Saat bildirimi ancak WhatsApp kılığında gösteriyor; durum artık kadranda olduğu için kapalı. Açmak için true yap ya da SAAT_BILDIRIM=1 ver.
let bildirimAcik = ortam["SAAT_BILDIRIM"] == "1"

// MARK: - Kadran

/// Kadranı çizen betik: depodaki kadranlar/terminal.py. Bulunamazsa kadran güncellenmez, müzik ekranı çalışmaya devam eder.
let kadranBetigi: String? = {
  let y = ortam["SAAT_KADRAN_BETIK"] ?? URL(fileURLWithPath: Bundle.main.bundlePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("kadranlar/terminal.py").path
  return FileManager.default.fileExists(atPath: y) ? y : nil
}()
let kadranTuru = ["NEEDS YOU": "bekliyor", "DEPLOY FAILED": "dustu", "Done": "bitti", "Deploying": "yayin", "Deploy queued": "yayin", "Working": "calisiyor"]
let saatDakika: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
/// Kadranda görünecek dört alan: tür (renk), proje satırı, durum satırı, alt satır. Süre sayılamaz, başlangıç saati yazılır.
func kadranSatirlari(_ e: Ekran) -> [String] {
  [kadranTuru[e.ust] ?? "hazir", e.alt, e.ust.lowercased(with: Locale(identifier: "en")), e.basi.map { "started " + saatDakika.string(from: $0) } ?? ""]
}
/// terminal.py'yi arka planda çalıştırır, kadran dosyasını ana kuyrukta verir.
func kadranUret(_ betik: String, _ s: [String], _ bitti: @escaping ([UInt8]?) -> Void) {
  DispatchQueue.global(qos: .utility).async {
    let cikti = NSTemporaryDirectory() + "saat-masa-kadran.bin"
    try? FileManager.default.removeItem(atPath: cikti)
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/python3"); p.arguments = [betik] + s + [cikti]
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    let d: Data? = {
      guard (try? p.run()) != nil else { return nil }
      let bekci = DispatchWorkItem { if p.isRunning { p.terminate() } }
      DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: bekci)
      p.waitUntilExit(); bekci.cancel()
      return p.terminationStatus == 0 ? try? Data(contentsOf: URL(fileURLWithPath: cikti)) : nil
    }()
    DispatchQueue.main.async { bitti(d.flatMap { $0.count > 100 ? [UInt8]($0) : nil }) }
  }
}

// MARK: - Mac'te yapılacaklar

typealias MedyaKomutu = @convention(c) (UInt32, CFDictionary?) -> Bool
let medya: MedyaKomutu? = {
  guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
        let s = dlsym(h, "MRMediaRemoteSendCommand") else { return nil }
  return unsafeBitCast(s, to: MedyaKomutu.self)
}()
func claudeAc() {
  guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") else { log("Claude uygulaması bulunamadı"); return }
  let c = NSWorkspace.OpenConfiguration(); c.activates = true
  NSWorkspace.shared.openApplication(at: u, configuration: c) { _, e in if let e { log("Claude açılamadı: \(e.localizedDescription)") } }
}
let sesKuyrugu = DispatchQueue(label: "ses")   // sırayla: üst üste basışlar aynı değeri okuyup adım kaybetmesin
func ses(_ fark: Int) {
  sesKuyrugu.async {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", "set volume output volume ((output volume of (get volume settings)) + (\(fark)))"]
    do { try p.run(); p.waitUntilExit() } catch { log("ses değişmedi: \(error.localizedDescription)") }
  }
}
func tus(_ k: UInt8) {
  switch k {
  case 0, 1, 2: masa.ac()
  case 3: log("tuş: sonraki şarkı → \(medya?(4, nil) ?? false)")
  case 4: log("tuş: önceki şarkı → \(medya?(5, nil) ?? false)")
  case 5: log("tuş: ses +"); ses(6)
  case 6: log("tuş: ses -"); ses(-6)
  default: log("bilinmeyen tuş \(k)")
  }
}

// MARK: - Bağlantı

final class Saat: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  private var merkez: CBCentralManager!
  private var cihaz: CBPeripheral?, yaz: CBCharacteristic?
  private var sira: [(b: [UInt8], gitti: (() -> Void)?)] = [], yoldaki: (() -> Void)?, deneme = 0, mesgul = false, tampon: [UInt8] = [], sonParca = Date()
  private(set) var hazir = false
  var baglandi: () -> Void = {}
  // Kadran yüklemesi, saat-kadran'daki sıranın aynısı: pil sorgusu, 1018 baytlık parçalar, saat ulaştığı konumu bildirir.
  private var kadran: [UInt8]?, kadranBitti: ((Bool) -> Void)?, konum = -1, pilSoruldu = false, parcalar: [Data] = [], ertelenen: [Data] = [], sonIlerleme = Date(), yineleme = 0

  override init() { super.init(); merkez = CBCentralManager(delegate: self, queue: .main) }

  func gonder(_ b: [UInt8], gitti: (() -> Void)? = nil) { guard hazir else { return }; sira.append((b, gitti)); siradaki() }
  private func siradaki() {
    guard kadran == nil, !mesgul, let yaz, let cihaz, !sira.isEmpty else { return }   // kadran giderken araya paket girmesin
    let x = sira.removeFirst(); yoldaki = x.gitti
    mesgul = true; cihaz.writeValue(Data(paket(x.b)), for: yaz, type: .withResponse)
  }
  private func sifirla() { hazir = false; yaz = nil; sira = []; yoldaki = nil; mesgul = false; tampon = []; deneme += 1; kadranSonu(false, nil) }

  /// Kadran dosyasını açık bağlantıdan yollar. Bitene dek öteki paketler sırada bekler.
  func kadranGonder(_ d: [UInt8], bitti: @escaping (Bool) -> Void) {
    guard hazir, kadran == nil else { bitti(false); return }
    kadran = d; kadranBitti = bitti; konum = -1; pilSoruldu = false; yineleme = 0; sonIlerleme = Date(); kadranIlerlet()
  }
  private func kadranIlerlet() {
    guard kadran != nil, konum < 0, !pilSoruldu, !mesgul, let yaz, let cihaz else { return }
    pilSoruldu = true; mesgul = true; yoldaki = nil
    cihaz.writeValue(Data(paket([2, 3, 0x10])), for: yaz, type: .withResponse)
  }
  private func parca(_ o: Int) {
    guard let k = kadran, yaz != nil, let cihaz else { return }
    konum = o; sonIlerleme = Date()
    let be = { (n: Int) -> [UInt8] in [24, 16, 8, 0].map { UInt8((n >> $0) & 255) } }
    let govde: [UInt8] = [7, 1, 0, 0] + be(k.count) + be(o) + Array(k[o..<min(o + 1018, k.count)])
    let d = paket(govde), m = cihaz.maximumWriteValueLength(for: .withoutResponse)
    var i = 0
    while i < d.count { let e = min(i + m, d.count); parcalar.append(Data(d[i..<e])); i = e }
    pompala()
  }
  private func pompala() {
    guard let yaz, let cihaz else { return }
    while !parcalar.isEmpty, cihaz.canSendWriteWithoutResponse { cihaz.writeValue(parcalar.removeFirst(), for: yaz, type: .withoutResponse) }
    if parcalar.isEmpty { ertelenen.forEach { cihaz.writeValue($0, for: yaz, type: .withoutResponse) }; ertelenen = [] }
  }
  func peripheralIsReady(toSendWriteWithoutResponse x: CBPeripheral) { pompala() }
  private func kadranSonu(_ oldu: Bool, _ neden: String?) {
    guard kadran != nil else { return }
    if let neden { log(neden) }
    let b = kadranBitti; kadran = nil; kadranBitti = nil; konum = -1; parcalar = []; pompala(); ertelenen = []
    b?(oldu); siradaki()
  }
  /// Saat 4 sn yanıt vermezse parça yinelenir, üç denemeden sonra vazgeçilir.
  func kadranNabiz() {
    guard kadran != nil, Date().timeIntervalSince(sonIlerleme) > 4 else { return }
    yineleme += 1
    if konum < 0 || yineleme > 3 { kadranSonu(false, "kadran yüklenemedi: saat yanıt vermedi"); return }
    log("kadran parçası yineleniyor (\(konum))"); parcalar = []; parca(konum)
  }

  func centralManagerDidUpdateState(_ m: CBCentralManager) {
    guard m.state == .poweredOn else { log("Bluetooth hazır değil (\(m.state.rawValue))"); sifirla(); cihaz = nil; return }
    if let x = m.retrieveConnectedPeripherals(withServices: [nus]).first(where: { $0.name == saatAdi }) { al(x) }
    else { log("saat aranıyor"); m.scanForPeripherals(withServices: nil) }
  }
  func centralManager(_ m: CBCentralManager, didDiscover x: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
    if cihaz == nil, x.name == saatAdi || ad[CBAdvertisementDataLocalNameKey] as? String == saatAdi { al(x) }
  }
  private func al(_ x: CBPeripheral) { cihaz = x; x.delegate = self; merkez.stopScan(); merkez.connect(x) }
  func centralManager(_ m: CBCentralManager, didConnect x: CBPeripheral) {
    sifirla(); x.discoverServices([nus])
    let d = deneme   // oturum açılmazsa bağlantı açık ama ölü kalırdı
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
      if d == self.deneme, !self.hazir, self.merkez.state == .poweredOn { log("oturum açılmadı, bağlantı yenileniyor"); self.merkez.cancelPeripheralConnection(x) }
    }
  }
  func centralManager(_ m: CBCentralManager, didFailToConnect x: CBPeripheral, error: Error?) { yeniden(x, "bağlanamadı", error) }
  func centralManager(_ m: CBCentralManager, didDisconnectPeripheral x: CBPeripheral, error: Error?) { yeniden(x, "bağlantı koptu", error) }
  private func yeniden(_ x: CBPeripheral, _ ne: String, _ e: Error?) {
    log("\(ne), görününce yeniden bağlanacak\(e.map { ": " + $0.localizedDescription } ?? "")"); sifirla()
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self.merkez.state == .poweredOn, self.cihaz === x { self.merkez.connect(x) } }
  }
  func peripheral(_ x: CBPeripheral, didDiscoverServices e: Error?) { for s in x.services ?? [] { x.discoverCharacteristics(nil, for: s) } }
  func peripheral(_ x: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    for ch in s.characteristics ?? [] {
      if ch.uuid.uuidString.hasPrefix("6E400002") { yaz = ch }
    }
    for ch in s.characteristics ?? [] where ch.uuid.uuidString.hasPrefix("6E400003") { x.setNotifyValue(true, for: ch) }
  }
  func peripheral(_ x: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
    guard ch.isNotifying else { log("bildirim kanalı açılamadı"); return }
    sira.insert(([3, 2, 0x20, 255, 255, 255, 255], nil), at: 0); siradaki()
  }
  func peripheral(_ x: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
    if let error { log("yazılamadı: \(error.localizedDescription)") } else { yoldaki?() }
    yoldaki = nil; mesgul = false; kadranIlerlet(); siradaki()
  }
  func peripheral(_ x: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
    guard let v = ch.value else { return }
    // Yarım kalan paket 2 sn içinde tamamlanmazsa atılır; yoksa sonraki tuşlar ona yapışırdı.
    if Date().timeIntervalSince(sonParca) > 2 { tampon = [] }
    sonParca = Date(); tampon += v
    if tampon.first != 0xAB { tampon = []; return }
    while let n = boy, tampon.count >= n { let p = Array(tampon[..<n]); tampon = Array(tampon[n...]); geldi(p) }
  }
  private var boy: Int? { tampon.count >= 6 ? 6 + (Int(tampon[2]) << 8 | Int(tampon[3])) : nil }
  private func geldi(_ b: [UInt8]) {
    guard b.count >= 9 else { return }
    let veri = Array(b[9...])
    if b[1] & 0x10 != 0 {
      if b[6] == 3, b[7] == 2 { hazir = true; log("saat bağlı"); baglandi() }
      if b[6] == 2, b[7] == 3, b.count > 9, kadran != nil, konum < 0, pilSoruldu {
        if b[9] < 8 { kadranSonu(false, "pil çok az (%\(b[9])), kadran yüklenmedi") } else { parca(0) }
      }
      if b[6] == 7, b[7] == 1, b.count >= 18, let dosya = kadran, konum >= 0 {
        let ulasan = b[14..<18].reduce(0) { $0 << 8 | Int($1) }
        if b[9] != 0 { kadranSonu(false, "saat kadranı reddetti, kod 0x" + String(b[9], radix: 16)) }
        else if ulasan >= dosya.count { kadranSonu(true, nil) }
        else if ulasan > konum { yineleme = 0; parca(ulasan) }
      }
      return
    }
    // Kadran parçası yarıdayken onay araya girerse parça bozulur; parça bitince gönderilir.
    let onay = Data(paket(Array(b[6..<9]), 0x11))
    if let yaz, let cihaz { if parcalar.isEmpty { cihaz.writeValue(onay, for: yaz, type: .withoutResponse) } else { ertelenen.append(onay) } }
    if b[6] == 4, b[7] == 2, let k = veri.first { tus(k) }
  }
}

// MARK: - Döngü

final class Masa {
  let saat: Saat? = kuru ? nil : Saat()
  private var oturum: [String: Oturum] = [:], ilk = true
  private var izleyiciler: [YayinIzleyici] = []
  private var dusen: [String: (url: String, ne: Date)] = [:]
  private var gorunen: Ekran?, gorunenBeri = Date()
  /// Kadrana en son yazılan satırlar; değişmedikçe yeniden yüklenmez.
  private var kadrandaki: [String]?, kadranIsi = false, kadranSonra = Date.distantPast, cizimHatasi = false
  /// Henüz saate ulaşmamış haberler. Bağlantı yokken birikir, artık geçerli değilse silinir.
  private var bekleyen: [(anahtar: String, baslik: String, metin: String, ne: Date, yolda: Bool)] = []

  init() {
    izleyiciler = yayinlariOku().map { YayinIzleyici($0) { [unowned self] y, k, sonuc in self.yayinHaberi(y, k, sonuc) } }
    log("izlenen yayın: \(izleyiciler.count)")
    log(kadranBetigi.map { "kadran betiği: " + $0 } ?? "kadran kapalı: terminal.py bulunamadı")
    saat?.baglandi = { [unowned self] in if let g = self.gorunen { paketler(g).forEach { self.gonder($0) } }
      for i in self.bekleyen.indices { self.bekleyen[i].yolda = false }; self.bildir() }
  }

  private func gonder(_ b: [UInt8], gitti: (() -> Void)? = nil) {
    guard kuru else { saat?.gonder(b, gitti: gitti); return }
    let t = { (x: ArraySlice<UInt8>) in String(decoding: x.prefix { $0 != 0 }, as: UTF8.self) }
    if b[1] == 1 { log("→ BİLDİRİM [\(t(b[42..<74]))] \(t(b[74...]))") }
    else if b[3] == 2, b[4] == 2 { log("→ ÜST  \(t(b[5...]))") }
    else if b[3] == 2, b[4] == 0 { log("→ ALT  \(t(b[5...]))") }
    else if b[3] == 0 { log("→ SÜRE \(t(b[5...]))") }
    DispatchQueue.main.async { gitti?() }
  }

  // Haberler
  private func ekle(_ anahtar: String, _ baslik: String, _ metin: String) {
    guard bildirimAcik else { return }
    bekleyen.removeAll { $0.anahtar == anahtar }; bekleyen.append((anahtar, baslik, metin, Date(), false)); log("haber: \(baslik), \(metin)"); bildir()
  }
  private func bildir() {
    guard kuru || saat?.hazir == true else { return }
    for i in bekleyen.indices where !bekleyen[i].yolda {
      bekleyen[i].yolda = true; let h = bekleyen[i]
      gonder(bildirim(h.baslik, h.metin)) { [unowned self] in self.bekleyen.removeAll { $0.anahtar == h.anahtar && $0.ne == h.ne } }
    }
  }
  private func yayinHaberi(_ y: Yayin, _ k: Kosu, _ sonuc: String) {
    let s = sure(k.updatedAt.timeIntervalSince(k.startedAt))
    switch sonuc {
    case "success": dusen[y.ad] = nil; ekle(k.url, y.ad, "Done, \(s)")
    case "kuyruk": ekle(k.url, y.ad, "Queued for 5 minutes, runner may be down")
    case "cancelled", "skipped": ekle(k.url, y.ad, "Cancelled")
    default: dusen[y.ad] = (k.url, Date()); ekle(k.url, y.ad, "FAILED, \(s)")
    }
  }

  // Durum
  func bak() {
    let yeni = durumlariOku(), simdi = Date()
    for (id, d) in yeni {
      if var o = oturum[id] {
        if o.durum != d {
          if d == .working, o.durum == .done || o.isBasi == nil { o.isBasi = simdi }
          if d == .done { o.isBasi = nil }
          o.durum = d; o.beri = simdi; o.haberVerildi = false
          bekleyen.removeAll { $0.anahtar == id }
          oturum[id] = o
        }
      } else {
        // Program açıldığında zaten bitmiş olan iş haber değildir, bekleyen ise haberdir.
        oturum[id] = Oturum(durum: d, beri: simdi, isBasi: d == .working ? simdi : nil, haberVerildi: ilk && d == .done)
      }
    }
    for id in oturum.keys where yeni[id] == nil {
      // "Bitti" dosyasını caps-isik sen dönünce siler; ulaşmamış haberin de anlamı kalmaz.
      oturum[id] = nil; bekleyen.removeAll { $0.anahtar == id }
    }
    ilk = false
    // 2 sn beklenir: kendiliğinden onaylanan izinler bir an "bekliyor" görünüp geçer.
    for (id, o) in oturum where !o.haberVerildi && o.durum != .working && simdi.timeIntervalSince(o.beri) >= 2 {
      oturum[id]!.haberVerildi = true
      ekle(id, projeAdi(id), o.durum == .waiting ? "Needs you" : "Done")
    }
    dusen = dusen.filter { simdi.timeIntervalSince($0.value.ne) < 30 * 60 }
    bekleyen.removeAll { simdi.timeIntervalSince($0.ne) > 30 * 60 }
    izleyiciler.forEach { $0.bak() }
    let e = sec()
    if e != gorunen { gorunen = e; gorunenBeri = simdi; paketler(e).forEach { gonder($0) } }
    saat?.kadranNabiz(); kadranBak()
  }
  /// Ekran 3 sn değişmeden durduysa kadranı yeniden çizdirip yollar. Aynı anda tek yükleme, en sık 15 sn'de bir (saatin belleği yorulmasın).
  private func kadranBak() {
    guard let betik = kadranBetigi, !kadranIsi, kuru || saat?.hazir == true, let e = gorunen else { return }
    let s = kadranSatirlari(e), simdi = Date()
    guard s != kadrandaki, simdi.timeIntervalSince(gorunenBeri) >= 3, simdi >= kadranSonra else { return }
    kadranIsi = true
    kadranUret(betik, s) { [unowned self] d in
      guard let d else {
        self.kadranIsi = false; self.kadranSonra = Date().addingTimeInterval(60)
        if !self.cizimHatasi { log("kadran çizilemedi (terminal.py)"); self.cizimHatasi = true }
        return
      }
      self.cizimHatasi = false
      let t0 = Date()
      let bitti = { (oldu: Bool) in
        self.kadranIsi = false; self.kadranSonra = Date().addingTimeInterval(oldu ? 15 * hiz : 60)
        if oldu { self.kadrandaki = s; log("kadran: \(s[1]), \(s[2]) (\(d.count) bayt, " + String(format: "%.1f sn)", Date().timeIntervalSince(t0))) }
      }
      if kuru { bitti(true) } else if let saat = self.saat { saat.kadranGonder(d, bitti: bitti) } else { bitti(false) }
    }
  }
  /// Tek ekranda yalnız en acil şey durur.
  private func sec() -> Ekran {
    func topla(_ d: Durum) -> String? {
      let sira = { (o: Oturum) in d == .working ? o.isBasi ?? o.beri : o.beri }
      let l = oturum.filter { $0.value.durum == d }.sorted { (sira($0.value), $0.key) < (sira($1.value), $1.key) }
      return l.first.map { projeAdi($0.key) + (l.count > 1 ? " +\(l.count - 1)" : "") }
    }
    if let a = topla(.waiting) { return Ekran(ust: "NEEDS YOU", alt: a) }
    // Aynı yayın yeniden koşuyorsa eski düşme gösterilmez; o da düşerse zaten geri gelir.
    let kosan = Set(izleyiciler.filter { $0.suren != nil }.map(\.y.ad))
    if let d = dusen.filter({ !kosan.contains($0.key) }).max(by: { $0.value.ne < $1.value.ne }) { return Ekran(ust: "DEPLOY FAILED", alt: d.key, sayfa: d.value.url) }
    if let a = topla(.done) { return Ekran(ust: "Done", alt: a) }
    if let i = izleyiciler.first(where: { $0.suren != nil }), let s = i.suren {
      return Ekran(ust: s.status == "in_progress" ? "Deploying" : "Deploy queued", alt: i.y.ad, basi: s.startedAt, sayfa: s.url)
    }
    if let a = topla(.working) { return Ekran(ust: "Working", alt: a, basi: oturum.values.filter { $0.durum == .working }.compactMap(\.isBasi).min()) }
    return Ekran(ust: "Ready", alt: "Claude Code")
  }
  /// Oynat tuşu: ekranda yayın varsa sayfasını, yoksa Claude'u açar.
  func ac() {
    if let u = gorunen?.sayfa.flatMap(URL.init(string:)), u.scheme == "https" { log("tuş: yayın sayfasını aç"); NSWorkspace.shared.open(u); dusen = dusen.filter { $0.value.url != u.absoluteString } }
    else { log("tuş: Claude'u öne getir"); claudeAc() }
  }
  func kapat() {
    log("kapanıyor")
    let e = Ekran(ust: "Off", alt: "saat-masa"); paketler(e).forEach { gonder($0) }
    var bekle = kadranIsi ? 5.0 : 1.0   // süren yükleme yarıda kesilmesin
    if let betik = kadranBetigi, let saat, saat.hazir, !kadranIsi, kadrandaki != nil {   // kadranda eski durum asılı kalmasın
      bekle = 8; kadranIsi = true
      kadranUret(betik, kadranSatirlari(e)) { d in
        guard let d else { exit(0) }
        saat.kadranGonder(d) { _ in DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) } }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + bekle) { exit(0) }
  }
}

if !kuru {   // iki kopya aynı saate bağlanırsa her tuş iki kez çalışır
  let k = open(NSTemporaryDirectory() + "local.saat-masa.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
  if k >= 0, flock(k, LOCK_EX | LOCK_NB) != 0 { log("zaten çalışıyor"); exit(0) }
}
let uyuma = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "saat durum ekranı")
let masa = Masa(); masa.bak()
let zamanlayici = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { _ in masa.bak() }
let sinyaller = [SIGTERM, SIGINT].map { n -> DispatchSourceSignal in
  signal(n, SIG_IGN); let k = DispatchSource.makeSignalSource(signal: n, queue: .main); k.setEventHandler { masa.kapat() }; k.resume(); return k
}
if kuru { let sn = args.count > 1 ? Double(args[1]) ?? 10 : 10; DispatchQueue.main.asyncAfter(deadline: .now() + sn) { exit(0) } }
RunLoop.main.run()
