import SwiftUI

let teal = Color(red: 0.30, green: 0.83, blue: 0.83)
let orange = Color(red: 1.0, green: 0.67, blue: 0.0)
let green = Color(red: 0.35, green: 0.71, blue: 0.35)
let red = Color(red: 1.0, green: 0.27, blue: 0.27)
let modeColors = [green, teal, red]

@main
struct VESCDisplayApp: App {
    @StateObject private var ble = BLE()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(ble)
                .preferredColorScheme(.dark)
                .tint(teal)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var ble: BLE
    var body: some View {
        Group {
            switch ble.phase {
            case .ready:
                TabView {
                    LiveView().tabItem { Label("En vivo", systemImage: "speedometer") }
                    SettingsView().tabItem { Label("Ajustes", systemImage: "gearshape") }
                    ModesView().tabItem { Label("Modos", systemImage: "flag.checkered") }
                    HistoryView().tabItem { Label("Historial", systemImage: "clock.arrow.circlepath") }
                }
            case .needPin:
                PinView()
            default:
                ConnectView()
            }
        }
        .alert(ble.notice ?? "", isPresented: Binding(get: { ble.notice != nil }, set: { if !$0 { ble.notice = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }
}

struct ConnectView: View {
    @EnvironmentObject var ble: BLE
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: icon).font(.system(size: 64)).foregroundStyle(teal)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
            Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if ble.phase == .searching || ble.phase == .connecting { ProgressView() }
            Spacer()
            Button("Buscar otra vez") { ble.retry() }.buttonStyle(.bordered)
        }
        .padding(28)
    }
    var icon: String {
        switch ble.phase {
        case .bluetoothOff: return "antenna.radiowaves.left.and.right.slash"
        case .oldFirmware: return "exclamationmark.triangle"
        default: return "antenna.radiowaves.left.and.right"
        }
    }
    var title: String {
        switch ble.phase {
        case .bluetoothOff: return "Bluetooth apagado"
        case .connecting: return "Conectando…"
        case .oldFirmware: return "Actualiza la pantalla"
        default: return "Buscando la pantalla"
        }
    }
    var detail: String {
        switch ble.phase {
        case .bluetoothOff: return "Activa el Bluetooth y permite que la app lo use en Ajustes > VESC Display."
        case .oldFirmware: return "Esta pantalla lleva un programa sin conexión con la app. Carga la última versión del firmware."
        default: return "Enciende el patinete. El iPhone tiene que estar emparejado con la pantalla en Ajustes > Bluetooth."
        }
    }
}

struct PinView: View {
    @EnvironmentObject var ble: BLE
    @State private var pin = ""
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "lock.fill").font(.system(size: 54)).foregroundStyle(orange)
            Text("PIN de la pantalla").font(.title2.bold())
            Text("El mismo que pide para entrar en Ajustes.").foregroundStyle(.secondary)
            SecureField("PIN", text: $pin)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .multilineTextAlignment(.center)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .frame(maxWidth: 200)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).stroke(teal.opacity(0.6)))
                .focused($focused)
                .onChange(of: pin) { v in
                    pin = String(v.filter(\.isNumber).prefix(4))
                    if pin.count == 4 { ble.unlock(pin: pin); pin = "" }
                }
            if let e = ble.pinError { Text(e).foregroundStyle(red) }
            Spacer()
            Spacer()
        }
        .padding(28)
        .onAppear { focused = true }
    }
}
