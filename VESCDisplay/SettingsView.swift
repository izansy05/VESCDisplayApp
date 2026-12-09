import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var ble: BLE
    @State private var s = Settings()
    @State private var newPin = ""
    @State private var ssid = ["", ""]
    @State private var pass = ["", ""]
    @State private var askNoPin = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Pares de polos: \(s.poles)", value: $s.poles, in: 1 ... 50)
                    Stepper("Rueda: \(String(format: "%.1f", s.wheel))\"", value: $s.wheel, in: 4 ... 30, step: 0.5)
                    Stepper("Celdas en serie: \(s.series)S", value: $s.series, in: 3 ... 30)
                    Stepper("Capacidad: \(s.cap) Ah", value: $s.cap, in: 2 ... 200)
                } header: { Text("Patinete") } footer: {
                    Text("Polos = imanes del motor ÷ 2. La velocidad, la distancia y la autonomía salen de estos valores.")
                }
                Section {
                    Picker("Conexión con el VESC", selection: $s.link) {
                        Text("UART").tag(0)
                        Text("CAN").tag(1)
                    }
                    Toggle("Bloqueo al encender", isOn: $s.lock)
                } footer: {
                    Text("Cambiar la conexión reinicia la pantalla. Con el bloqueo, el patinete no anda hasta desbloquearla con el PIN o con tu iPhone.")
                }
                Section {
                    Button(ble.busy ? "Guardando…" : "Guardar en la pantalla") { ble.save(s) }
                        .disabled(s == ble.cfg || ble.busy)
                        .frame(maxWidth: .infinity)
                }

                Section {
                    SecureField("PIN nuevo (4 cifras)", text: $newPin).keyboardType(.numberPad)
                        .onChange(of: newPin) { v in newPin = String(v.filter(\.isNumber).prefix(4)) }
                    Button("Cambiar PIN") {
                        if newPin == "0000" { askNoPin = true } else { ble.changePin(newPin); newPin = "" }
                    }
                    .disabled(newPin.count != 4 || ble.busy)
                } header: { Text("PIN") } footer: {
                    Text("Es el mismo PIN para desbloquear la pantalla y para entrar en Ajustes. 0000 quita el PIN y el bloqueo.")
                }

                ForEach(0 ..< 2, id: \.self) { i in
                    Section {
                        TextField("Nombre de la red", text: $ssid[i]).textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField(ble.cfg.wifi[i].isEmpty ? "Contraseña" : "Contraseña (escríbela otra vez)", text: $pass[i])
                        Button("Guardar red") { ble.saveWifi(i, ssid: ssid[i], pass: pass[i]); pass[i] = "" }
                            .disabled(ble.busy || (ssid[i].isEmpty && ble.cfg.wifi[i].isEmpty))
                        if !ble.cfg.wifi[i].isEmpty {
                            Button("Quitar red", role: .destructive) { ble.saveWifi(i, ssid: "", pass: ""); ssid[i] = "" }
                        }
                    } header: { Text(i == 0 ? "Wi-Fi 1" : "Wi-Fi 2") } footer: {
                        if i == 1 { Text("Para la hora y el tiempo. Solo redes de 2,4 GHz: en el Compartir Internet del iPhone activa Maximizar compatibilidad.") }
                    }
                }
            }
            .navigationTitle("Ajustes")
            .confirmationDialog("¿Quitar el PIN?", isPresented: $askNoPin, titleVisibility: .visible) {
                Button("Quitar PIN y bloqueo", role: .destructive) { ble.changePin("0000"); newPin = "" }
            } message: { Text("Cualquiera podrá entrar en Ajustes y el patinete dejará de bloquearse.") }
        }
        .onAppear { s = ble.cfg; ssid = ble.cfg.wifi }
        .onChange(of: ble.cfg) { c in s = c; ssid = c.wifi }
    }
}
