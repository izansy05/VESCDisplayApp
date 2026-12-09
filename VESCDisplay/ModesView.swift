import SwiftUI

struct ModesView: View {
    @EnvironmentObject var ble: BLE
    @State private var s = Settings()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Enviar los límites al VESC", isOn: $s.mctl)
                } footer: {
                    Text("Apagado, el modo solo se muestra. Pon antes en VESC Tool los máximos de tu motor: los modos nunca los superan.")
                }
                ForEach(0 ..< 3, id: \.self) { m in
                    Section {
                        Stepper(value: kmh(m), in: 5 ... 121) {
                            Text("Velocidad máxima: ") + Text(s.lim[m].kmh == 0 ? "sin límite" : "\(s.lim[m].kmh) km/h").bold()
                        }
                        Stepper(value: $s.lim[m].batA, in: 1 ... 300) {
                            Text("Batería: ") + Text("\(s.lim[m].batA) A").bold()
                        }
                        Stepper(value: $s.lim[m].phA, in: 5 ... 500, step: 5) {
                            Text("Motor: ") + Text("\(s.lim[m].phA) A").bold()
                        }
                    } header: {
                        Text(modeNames[m]).foregroundStyle(modeColors[m]).font(.headline)
                    }
                }
                Section {
                    Button(ble.busy ? "Guardando…" : "Guardar modos") { ble.saveModes(s) }
                        .disabled((s.lim == ble.cfg.lim && s.mctl == ble.cfg.mctl) || ble.busy)
                        .frame(maxWidth: .infinity)
                } footer: {
                    Text("En vías públicas cumple el límite de tu país. RACE sin límite es solo para circuito o terreno privado.")
                }
            }
            .navigationTitle("Modos")
        }
        .onAppear { s = ble.cfg }
        .onChange(of: ble.cfg) { c in s = c }
    }

    /// 5..120 km/h; pasado 120 = sin limite (0), como en la pantalla
    func kmh(_ m: Int) -> Binding<Int> {
        Binding(get: { s.lim[m].kmh == 0 ? 121 : s.lim[m].kmh },
                set: { s.lim[m].kmh = $0 > 120 ? 0 : $0 })
    }
}
