import Foundation
import CoreBluetooth
import Security

// Servicio de ajustes de la pantalla (ver VESC_Display.ino, "APP DEL IPHONE")
let cfgService = CBUUID(string: "7d2e0001-6f3a-4c1e-9b8a-56a1d3c0e001")
let cfgRx = CBUUID(string: "7d2e0002-6f3a-4c1e-9b8a-56a1d3c0e001")
let cfgTx = CBUUID(string: "7d2e0003-6f3a-4c1e-9b8a-56a1d3c0e001")
let nusService = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")

/// Conexion con la pantalla: mensajes JSON de una linea en los dos sentidos
final class BLE: NSObject, ObservableObject {
    enum Phase { case bluetoothOff, searching, connecting, oldFirmware, needPin, ready }

    @Published var phase: Phase = .searching
    @Published var cfg = Settings()
    @Published var live: Live?
    @Published var rides: [Ride] = []
    @Published var faults: [Fault] = []
    @Published var stats = Stats()
    @Published var pinError: String?
    @Published var notice: String?
    @Published var busy = false

    private var cm: CBCentralManager!
    private var per: CBPeripheral?
    private var rx: CBCharacteristic?
    private var buf = Data()
    private var wantLive = false
    private var connectTimer: Timer?
    private let lastKey = "lastPeripheral"

    override init() {
        super.init()
        cm = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Buscar y conectar

    private func find() {
        guard cm.state == .poweredOn else { return }
        phase = .searching
        // 1) La que ya esta conectada al iPhone (notificaciones, desbloqueo)
        let known = cm.retrieveConnectedPeripherals(withServices: [cfgService]) +
            cm.retrieveConnectedPeripherals(withServices: [nusService]).filter { ($0.name ?? "").hasPrefix("VESC Disp") }
        if let p = known.first { connect(p); return }
        // 2) La de la ultima vez
        if let s = UserDefaults.standard.string(forKey: lastKey), let id = UUID(uuidString: s),
           let p = cm.retrievePeripherals(withIdentifiers: [id]).first {
            connect(p)
            connectTimer?.invalidate()
            connectTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
                guard let self, self.phase == .connecting, let p = self.per else { return }
                self.cm.cancelPeripheralConnection(p)
                self.per = nil
                self.scan()
            }
            return
        }
        scan()
    }

    private func scan() {
        phase = .searching
        cm.scanForPeripherals(withServices: [nusService], options: nil)
    }

    private func connect(_ p: CBPeripheral) {
        cm.stopScan()
        per = p
        p.delegate = self
        phase = .connecting
        cm.connect(p, options: nil)
    }

    func retry() {
        if let p = per { cm.cancelPeripheralConnection(p) }
        per = nil
        rx = nil
        find()
    }

    // MARK: - Enviar

    func send(_ d: JSON) {
        guard let p = per, let rx, var data = try? JSONSerialization.data(withJSONObject: d) else { return }
        data.append(0x0A)
        let n = max(20, p.maximumWriteValueLength(for: .withResponse))
        var i = 0
        while i < data.count {
            p.writeValue(data.subdata(in: i ..< min(i + n, data.count)), for: rx, type: .withResponse)
            i += n
        }
    }

    func unlock(pin: String) {
        pinError = nil
        send(["c": "auth", "pin": pin])
        pendingPin = pin
    }
    private var pendingPin: String?

    func setLive(_ on: Bool) {
        wantLive = on
        if phase == .ready { send(["c": "live", "on": on]) }
    }

    func save(_ s: Settings) {
        busy = true
        send(["c": "set", "poles": s.poles, "wheel": s.wheel, "series": s.series, "cap": s.cap,
              "link": s.link, "lock": s.lock])
    }

    func saveModes(_ s: Settings) {
        busy = true
        send(["c": "set", "mctl": s.mctl, "lim": s.lim.map { [$0.kmh, $0.batA, $0.phA] }])
    }

    func setMode(_ m: Int) { send(["c": "set", "mode": m]) }

    func changePin(_ p: String) {
        busy = true
        send(["c": "pin", "new": p])
        pendingPin = p
    }

    func saveWifi(_ i: Int, ssid: String, pass: String) {
        busy = true
        send(["c": "wifi", "i": i, "ssid": ssid, "pass": pass])
    }

    func loadHistory() {
        send(["c": "rides"])
        send(["c": "faults"])
    }

    func clear(_ what: String) { send(["c": "clear", "what": what]) }

    // MARK: - Recibir

    private func handle(_ d: JSON) {
        let c = d.str("c") ?? ""
        if d.str("err") == "auth" { phase = .needPin; return }
        switch c {
        case "hello":
            cfg.ver = d.str("ver") ?? ""
            if d.bool("auth") == true { authed() }
            else if let saved = Keychain.pin(for: per?.identifier) { send(["c": "auth", "pin": saved]); pendingPin = saved }
            else { phase = .needPin }
        case "auth":
            if d.bool("ok") == true {
                Keychain.setPin(pendingPin, for: per?.identifier)
                authed()
            } else {
                Keychain.setPin(nil, for: per?.identifier)
                if let w = d.int("wait") { pinError = "Demasiados intentos. Espera \(w) s." }
                else if pendingPin != nil { pinError = "PIN incorrecto." }
                phase = .needPin
            }
            pendingPin = nil
        case "get":
            cfg = Settings(d)
        case "set":
            cfg = Settings(d)
            busy = false
            notice = d.bool("restart") == true ? "Guardado. La pantalla se reinicia para cambiar la conexión." : "Guardado en la pantalla."
        case "wifi":
            busy = false
            if d.bool("ok") == true {
                cfg = Settings(d)
                notice = d.bool("restart") == true ? "Wi-Fi guardado. La pantalla se reinicia cuando el patinete esté parado." : "Wi-Fi guardado."
            } else { notice = "No se ha guardado: la contraseña debe tener al menos 8 caracteres." }
        case "pin":
            busy = false
            if d.bool("ok") == true {
                cfg.pin = d.bool("pin") ?? cfg.pin
                Keychain.setPin(pendingPin, for: per?.identifier)
                notice = cfg.pin ? "PIN cambiado." : "PIN quitado: la pantalla ya no pide PIN ni se bloquea."
            } else { notice = "El PIN tiene que ser de 4 cifras." }
            pendingPin = nil
        case "live":
            if d["ok"] == nil { live = Live(d) }
        case "rides":
            rides = ((d["r"] as? [[Any]]) ?? []).map {
                Ride(epoch: Int(num($0, 0)), secs: Int(num($0, 1)), km: num($0, 2), wh: num($0, 3), vmax: num($0, 4), bestLap: num($0, 5))
            }
            var s = Stats()
            if let a = d["mk"] as? [Any], a.count == 3 { s.modeKm = (0 ..< 3).map { num(a, $0) } }
            if let a = d["ms"] as? [Any], a.count == 3 { s.modeSec = (0 ..< 3).map { Int(num(a, $0)) } }
            if let a = d["perf"] as? [Any] { s.perf = (0 ..< 4).map { num(a, $0) } }
            s.top = d.dbl("top") ?? 0
            stats = s
        case "faults":
            faults = ((d["f"] as? [[Any]]) ?? []).map {
                Fault(epoch: Int(num($0, 0)), odo: num($0, 1), code: Int(num($0, 2)), vesc: Int(num($0, 3)),
                      count: Int(num($0, 4)), name: $0.count > 5 ? ($0[5] as? String ?? "") : "")
            }
        case "clear":
            loadHistory()
        default:
            break
        }
    }

    private func authed() {
        phase = .ready
        pinError = nil
        send(["c": "get"])
        if wantLive { send(["c": "live", "on": true]) }
    }
}

extension BLE: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { find() } else { phase = .bluetoothOff }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        guard name.hasPrefix("VESC Disp") else { return }   // otros modulos VESC tambien anuncian NUS
        connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        connectTimer?.invalidate()
        UserDefaults.standard.set(p.identifier.uuidString, forKey: lastKey)
        p.discoverServices([cfgService])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.retry() }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        rx = nil
        live = nil
        busy = false
        phase = .searching
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.cm.state == .poweredOn else { return }
            self.per = p
            p.delegate = self
            self.phase = .connecting
            self.cm.connect(p, options: nil)   // vuelve sola cuando la pantalla se enciende
        }
    }
}

extension BLE: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == cfgService }) else { phase = .oldFirmware; return }
        p.discoverCharacteristics([cfgRx, cfgTx], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            if ch.uuid == cfgRx { rx = ch }
            if ch.uuid == cfgTx { p.setNotifyValue(true, for: ch) }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard ch.uuid == cfgTx, ch.isNotifying else { return }
        buf.removeAll()
        send(["c": "hello"])
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard ch.uuid == cfgTx, let v = ch.value else { return }
        buf.append(v)
        if buf.count > 64_000 { buf.removeAll() }
        while let nl = buf.firstIndex(of: 0x0A) {
            let line = buf.subdata(in: buf.startIndex ..< nl)
            buf.removeSubrange(buf.startIndex ... nl)
            if let d = try? JSONSerialization.jsonObject(with: line) as? JSON { handle(d) }
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if error != nil { busy = false; notice = "No se ha podido enviar. Comprueba que el iPhone está emparejado con la pantalla." }
    }
}

/// El PIN se guarda en el llavero del iPhone para no pedirlo cada vez
enum Keychain {
    private static func key(_ id: UUID?) -> String { "pin-" + (id?.uuidString ?? "x") }

    static func pin(for id: UUID?) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key(id),
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func setPin(_ pin: String?, for id: UUID?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key(id)]
        SecItemDelete(q as CFDictionary)
        guard let pin, let d = pin.data(using: .utf8) else { return }
        var add = q
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
