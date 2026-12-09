import SwiftUI

struct LiveView: View {
    @EnvironmentObject var ble: BLE
    var body: some View {
        let l = ble.live ?? Live()
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    gauge(l)
                    modePicker(l)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        Tile(label: "Batería", value: "\(l.pct)", unit: "%", color: l.pct < 15 ? red : green,
                             sub: String(format: "%.1f V", l.volts))
                        Tile(label: "Autonomía", value: Fmt.one(l.range), unit: "km", sub: String(format: "%.1f Wh/km", l.whkm))
                        Tile(label: "Motor", value: "\(l.tMotor)", unit: "°C", color: l.tMotor >= 90 ? red : .primary)
                        Tile(label: "Controlador", value: "\(l.tFet)", unit: "°C", color: l.tFet >= 75 ? red : .primary)
                        Tile(label: "Viaje", value: String(format: "%.2f", l.trip), unit: "km")
                        Tile(label: "Cuentakilómetros", value: Fmt.one(l.odo), unit: "km")
                    }
                    HStack(spacing: 16) {
                        status(l.online ? "VESC conectado (\(l.vescs))" : "Sin VESC", ok: l.online)
                        status(l.wifi ? "Wi-Fi" : "Sin Wi-Fi", ok: l.wifi)
                        if l.locked { status("Bloqueada", ok: false) }
                    }
                    .font(.footnote)
                    if l.fault != 0 {
                        Label("Fallo del VESC activo (código \(l.fault))", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(red).font(.subheadline.bold())
                    }
                    if !ble.cfg.ver.isEmpty {
                        Text("Pantalla v\(ble.cfg.ver)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("En vivo")
        }
        .onAppear { ble.setLive(true) }
        .onDisappear { ble.setLive(false) }
    }

    func gauge(_ l: Live) -> some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * min(l.speed / 60, 1)).stroke(teal, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.25), value: l.speed)
            VStack(spacing: 0) {
                Text("\(Int(l.speed.rounded()))").font(.system(size: 84, weight: .bold, design: .rounded)).monospacedDigit()
                Text("km/h").foregroundStyle(.secondary)
                Text(String(format: "%.1f kW", l.kw)).font(.headline).foregroundStyle(orange).padding(.top, 6)
            }
        }
        .frame(width: 250, height: 250)
        .padding(.top, 6)
    }

    func modePicker(_ l: Live) -> some View {
        HStack(spacing: 8) {
            ForEach(0 ..< 3, id: \.self) { m in
                Button { ble.setMode(m) } label: {
                    Text(modeNames[m]).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(l.mode == m ? modeColors[m].opacity(0.25) : Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(l.mode == m ? modeColors[m] : .clear, lineWidth: 2))
                        .foregroundStyle(l.mode == m ? modeColors[m] : .secondary)
                }
            }
        }
    }

    func status(_ t: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ok ? green : Color.gray).frame(width: 8, height: 8)
            Text(t).foregroundStyle(.secondary)
        }
    }
}

struct Tile: View {
    var label: String
    var value: String
    var unit: String
    var color: Color = .primary
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(color)
                Text(unit).foregroundStyle(.secondary)
            }
            if let sub { Text(sub).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
    }
}
