import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var ble: BLE
    @State private var askClear: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Récords") {
                    let names = ["0-30 km/h", "0-50 km/h", "0-100 km/h", "100 m"]
                    ForEach(0 ..< 4, id: \.self) { k in
                        row(names[k], ble.stats.perf[k] > 0 ? String(format: "%.2f s", ble.stats.perf[k]) : "—")
                    }
                    row("Velocidad máxima", ble.stats.top > 0 ? "\(Fmt.one(ble.stats.top)) km/h" : "—")
                }
                Section("Por modo") {
                    ForEach(0 ..< 3, id: \.self) { m in
                        HStack {
                            Text(modeNames[m]).foregroundStyle(modeColors[m]).bold()
                            Spacer()
                            Text("\(Fmt.one(ble.stats.modeKm[m])) km · \(Fmt.duration(ble.stats.modeSec[m]))").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    if ble.rides.isEmpty { Text("Todavía no hay viajes.").foregroundStyle(.secondary) }
                    ForEach(ble.rides) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(Fmt.date(r.epoch, localAsUTC: true)).bold()
                                Spacer()
                                Text(String(format: "%.2f km", r.km)).bold().foregroundStyle(teal)
                            }
                            Text(detail(r)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if !ble.rides.isEmpty { Button("Borrar viajes", role: .destructive) { askClear = "rides" } }
                } header: { Text("Viajes") }
                Section {
                    if ble.faults.isEmpty { Text("Sin fallos.").foregroundStyle(.secondary) }
                    ForEach(ble.faults) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(f.name).bold().foregroundStyle(red)
                                if f.count > 1 { Text("×\(f.count)").foregroundStyle(.secondary) }
                            }
                            Text("\(Fmt.date(f.epoch, localAsUTC: false)) · \(Fmt.one(f.odo)) km · VESC \(f.vesc)")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if !ble.faults.isEmpty { Button("Borrar fallos", role: .destructive) { askClear = "faults" } }
                } header: { Text("Fallos del VESC") }
            }
            .navigationTitle("Historial")
            .refreshable { ble.loadHistory() }
            .confirmationDialog(askClear == "rides" ? "¿Borrar todos los viajes?" : "¿Borrar el registro de fallos?",
                                isPresented: Binding(get: { askClear != nil }, set: { if !$0 { askClear = nil } }),
                                titleVisibility: .visible) {
                Button("Borrar", role: .destructive) { if let w = askClear { ble.clear(w) } }
            } message: { Text(askClear == "rides" ? "También se borran los km por modo." : "No se puede deshacer.") }
        }
        .onAppear { ble.loadHistory() }
    }

    func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().foregroundStyle(.secondary) }
    }

    func detail(_ r: Ride) -> String {
        var s = "\(Fmt.duration(r.secs)) · máx \(Fmt.one(r.vmax)) km/h"
        if r.km > 0.05 { s += " · \(Int((r.wh / r.km).rounded())) Wh/km" }
        if r.bestLap > 0 { s += " · vuelta \(Fmt.one(r.bestLap)) s" }
        return s
    }
}
