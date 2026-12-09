import Foundation

typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func int(_ k: String) -> Int? { (self[k] as? NSNumber)?.intValue }
    func dbl(_ k: String) -> Double? { (self[k] as? NSNumber)?.doubleValue }
    func bool(_ k: String) -> Bool? { (self[k] as? NSNumber)?.boolValue }
    func str(_ k: String) -> String? { self[k] as? String }
}

func num(_ a: [Any], _ i: Int) -> Double { i < a.count ? ((a[i] as? NSNumber)?.doubleValue ?? 0) : 0 }

/// Limites de un modo de conduccion (kmh 0 = sin limite)
struct ModeLim: Equatable {
    var kmh: Int
    var batA: Int
    var phA: Int
}

let modeNames = ["ECO", "NORMAL", "RACE"]

/// Ajustes de la pantalla (lo que contesta "get")
struct Settings: Equatable {
    var ver = ""
    var poles = 15
    var wheel = 10.0
    var series = 13
    var cap = 20
    var link = 0          // 0 UART, 1 CAN
    var lock = true
    var mctl = false
    var mode = 1
    var pin = true
    var lim = [ModeLim(kmh: 25, batA: 15, phA: 30), ModeLim(kmh: 40, batA: 30, phA: 60), ModeLim(kmh: 0, batA: 50, phA: 100)]
    var wifi = ["", ""]

    init() {}
    init(_ d: JSON) {
        ver = d.str("ver") ?? ""
        poles = d.int("poles") ?? poles
        wheel = d.dbl("wheel") ?? wheel
        series = d.int("series") ?? series
        cap = d.int("cap") ?? cap
        link = d.int("link") ?? link
        lock = d.bool("lock") ?? lock
        mctl = d.bool("mctl") ?? mctl
        mode = d.int("mode") ?? mode
        pin = d.bool("pin") ?? pin
        if let L = d["lim"] as? [[Any]], L.count == 3 {
            lim = L.map { ModeLim(kmh: Int(num($0, 0)), batA: Int(num($0, 1)), phA: Int(num($0, 2))) }
        }
        if let W = d["wifi"] as? [String], W.count == 2 { wifi = W }
    }
}

/// Datos en vivo (cada 250 ms)
struct Live {
    var online = false, speed = 0.0, pct = 0, volts = 0.0, range = 0.0
    var tMotor = 0, tFet = 0, kw = 0.0, duty = 0, trip = 0.0, odo = 0.0, whkm = 0.0
    var mode = 1, vescs = 0, locked = false, wifi = false, fault = 0

    init() {}
    init(_ d: JSON) {
        online = d.bool("on") ?? false
        speed = d.dbl("spd") ?? 0
        pct = d.int("pct") ?? 0
        volts = d.dbl("v") ?? 0
        range = d.dbl("rng") ?? 0
        tMotor = d.int("tm") ?? 0
        tFet = d.int("tf") ?? 0
        kw = d.dbl("kw") ?? 0
        duty = d.int("duty") ?? 0
        trip = d.dbl("trip") ?? 0
        odo = d.dbl("odo") ?? 0
        whkm = d.dbl("whkm") ?? 0
        mode = d.int("mode") ?? 1
        vescs = d.int("n") ?? 0
        locked = d.bool("lockd") ?? false
        wifi = d.bool("wifi") ?? false
        fault = d.int("fault") ?? 0
    }
}

struct Ride: Identifiable {
    let id = UUID()
    var epoch: Int        // hora local guardada como si fuera UTC (0 = sin hora)
    var secs: Int
    var km, wh, vmax, bestLap: Double
}

struct Fault: Identifiable {
    let id = UUID()
    var epoch: Int        // hora UTC real (0 = sin hora)
    var odo: Double
    var code, vesc, count: Int
    var name: String
}

/// Estadisticas: km y tiempo por modo, records de aceleracion, velocidad maxima
struct Stats {
    var modeKm = [0.0, 0.0, 0.0]
    var modeSec = [0, 0, 0]
    var perf = [0.0, 0.0, 0.0, 0.0]   // 0-30, 0-50, 0-100 km/h, 100 m (segundos, 0 = sin record)
    var top = 0.0
}

enum Fmt {
    static func duration(_ s: Int) -> String {
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h) h \(m) min" : "\(m) min"
    }
    static func date(_ epoch: Int, localAsUTC: Bool) -> String {
        guard epoch > 0 else { return "Sin hora" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM yyyy, HH:mm"
        if localAsUTC { f.timeZone = TimeZone(identifier: "UTC") }
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(epoch)))
    }
    static func one(_ v: Double) -> String { String(format: "%.1f", v) }
}
