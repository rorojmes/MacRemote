import rootshellVNC
import SwiftUI
import UIKit

/// Formulario propio + Keychain; la sesión, el render y la entrada (incluidos
/// los gestos nativos de «Compartir pantalla» de Apple) los pone rootshellVNC.
struct ContentView: View {
    @State private var session: VNCSession
    @State private var clipboardSynchronizer: VNCClipboardSynchronizer

    @AppStorage("quality") private var quality = "adaptive"
    @AppStorage("displaySize") private var displaySize = "grande"
    @AppStorage("pointerMode") private var pointerMode = "direct"
    @AppStorage("remoteAudio") private var remoteAudio = true

    init() {
        let session = VNCSession(configuration: Self.configuration(
            quality: UserDefaults.standard.string(forKey: "quality") ?? "adaptive",
            displaySize: UserDefaults.standard.string(forKey: "displaySize") ?? "grande",
            remoteAudio: UserDefaults.standard.object(forKey: "remoteAudio") as? Bool ?? true
        ))
        self._session = State(initialValue: session)
        self._clipboardSynchronizer = State(
            initialValue: VNCClipboardSynchronizer(session: session))
    }

    private static func configuration(
        quality: String, displaySize: String, remoteAudio: Bool
    ) -> VNCConfiguration {
        // High Performance: HEVC de baja latencia por UDP (Tailscale lo lleva
        // bien) y escritorio virtual con la relación de aspecto del iPad.
        // Si la red no da para UDP, la propia librería cae a modo Standard.
        var configuration = VNCConfiguration(
            videoQualityMode: VNCConfiguration.VideoQualityMode(rawValue: quality) ?? .adaptive,
            displaySizingMode: .matchClient,
            enableRemoteAudio: remoteAudio
        )
        // Menos resolución lógica = interfaz más grande y tocable.
        configuration.fixedVirtualDisplayPointSize = switch displaySize {
        case "amplio": CGSize(width: 1360, height: 944)
        case "ipad": CGSize(width: 1184, height: 824)
        default: CGSize(width: 1024, height: 712) // grande
        }
        return configuration
    }

    var body: some View {
        Group {
            switch session.connectionState {
            case .idle, .disconnected, .failed:
                ConnectionView(
                    failureReason: failureReason,
                    quality: $quality,
                    displaySize: $displaySize,
                    pointerMode: $pointerMode,
                    remoteAudio: $remoteAudio,
                    onConnect: connect
                )
            case .connecting:
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large)
                        Text(session.connectionPhaseDescription ?? "Conectando…")
                            .foregroundStyle(.white)
                        Button("Cancelar", role: .cancel) { session.disconnect() }
                            .buttonStyle(.bordered)
                    }
                    .padding(28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            case .connected, .reconnecting, .disconnecting:
                RemoteDesktopView(
                    session: session,
                    clipboardSynchronizer: clipboardSynchronizer,
                    initialPointerMode: RemotePointerMode(rawValue: pointerMode) ?? .direct,
                    touchGestures: RemoteTouchGestureConfiguration(holdDuration: 0.2)
                )
                .ignoresSafeArea()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
            }
        }
        .onChange(of: session.connectionState) { _, state in
            // Que el iPad no se duerma mientras controlas el Mac.
            UIApplication.shared.isIdleTimerDisabled = state.isConnected
        }
    }

    private var failureReason: String? {
        if case .failed(let reason) = session.connectionState { return Self.friendly(reason) }
        return nil
    }

    private static func friendly(_ reason: String) -> String {
        let text = reason.lowercased()
        if text.contains("auth") || text.contains("password") || text.contains("credential") {
            return "El Mac rechazó el usuario o la contraseña. Revisa que sean los de tu cuenta del Mac."
        }
        if text.contains("nosuchrecord") || text.contains("dns") || text.contains("resolve") {
            return "No se pudo resolver el host. Usa el nombre MagicDNS completo o la IP 100.x.x.x de Tailscale."
        }
        if text.contains("timed out") || text.contains("timeout") {
            return "El Mac no respondió a tiempo. ¿Está despierto, enchufado y con Tailscale conectado?"
        }
        if text.contains("refused") {
            return "El Mac rechazó la conexión. Comprueba que «Compartir pantalla» esté activado."
        }
        if text.contains("unreachable") || text.contains("no route") {
            return "Mac inalcanzable. Comprueba que Tailscale esté conectado en el iPad y en el Mac."
        }
        return reason
    }

    private func connect(_ credentials: VNCCredentials, account: String) {
        // Sesión nueva en cada conexión para aplicar los ajustes elegidos.
        let newSession = VNCSession(configuration: Self.configuration(
            quality: quality, displaySize: displaySize, remoteAudio: remoteAudio))
        session = newSession
        clipboardSynchronizer = VNCClipboardSynchronizer(session: newSession)
        Task {
            do {
                try await newSession.connect(credentials: credentials)
                // Guardar la contraseña solo si el Mac la aceptó.
                Keychain.save(password: credentials.password, account: account)
            } catch {
                // El estado .failed de la sesión ya muestra el motivo.
            }
        }
    }
}

// MARK: - Pantalla de conexión

private struct ConnectionView: View {
    let failureReason: String?
    @Binding var quality: String
    @Binding var displaySize: String
    @Binding var pointerMode: String
    @Binding var remoteAudio: Bool
    let onConnect: (VNCCredentials, String) -> Void

    @AppStorage("host") private var host = "mac.tu-tailnet.ts.net"
    @AppStorage("port") private var port = 5900
    @AppStorage("username") private var username = ""
    @State private var password = ""

    private var account: String { "\(username)@\(host)" }
    private var canConnect: Bool {
        !host.trimmingCharacters(in: .whitespaces).isEmpty
            && !username.isEmpty && !password.isEmpty
            && (1...65535).contains(port)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 6) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 44))
                        .foregroundStyle(.tint)
                    Text("MacRemote")
                        .font(.largeTitle.bold())
                    Text("Tu Mac por Tailscale, sin abrir puertos")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 14) {
                    field("Host (MagicDNS o IP 100.x.x.x)", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    HStack(spacing: 14) {
                        field("Puerto", text: Binding(
                            get: { String(port) },
                            set: { port = Int($0.filter(\.isNumber)) ?? 5900 }
                        ))
                        .keyboardType(.numberPad)
                        .frame(maxWidth: 110)
                        field("Usuario del Mac", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    SecureField("Contraseña de tu cuenta del Mac", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(connect)
                }

                DisclosureGroup("Ajustes de sesión") {
                    VStack(alignment: .leading, spacing: 14) {
                        picker("Calidad", selection: $quality, options: [
                            ("adaptive", "Alta"),
                            ("standard", "Estándar"),
                            ("fullQuality", "Sin pérdida"),
                        ])
                        picker("Escritorio", selection: $displaySize, options: [
                            ("grande", "Grande"),
                            ("ipad", "iPad"),
                            ("amplio", "Amplio"),
                        ])
                        picker("Puntero", selection: $pointerMode, options: [
                            ("direct", "Directo"),
                            ("trackpad", "Trackpad"),
                        ])
                        Toggle("Audio del Mac", isOn: $remoteAudio)
                    }
                    .padding(.top, 8)
                }
                .font(.subheadline)

                if let failureReason {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Sin conexión", systemImage: "exclamationmark.triangle.fill")
                            .font(.headline)
                        Text(failureReason)
                            .font(.footnote)
                        Button("Reintentar", action: connect)
                            .disabled(!canConnect)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }

                Button(action: connect) {
                    Text("Conectar").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canConnect)

                Text("La contraseña se guarda en el Keychain de este iPad solo tras conectar bien. En el Mac: Ajustes → General → Compartir → «Compartir pantalla» activado y tu usuario con permiso.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .onAppear { password = Keychain.load(account: account) ?? password }
        .onChange(of: account) { _, newAccount in
            password = Keychain.load(account: newAccount) ?? ""
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
    }

    private func picker(
        _ title: String, selection: Binding<String>, options: [(String, String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(options, id: \.0) { value, label in
                    Text(label).tag(value)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func connect() {
        guard canConnect else { return }
        onConnect(
            VNCCredentials(
                host: host.trimmingCharacters(in: .whitespaces),
                port: UInt16(port),
                password: password,
                username: username
            ),
            account
        )
    }
}
