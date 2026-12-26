import rootshellVNC
import SwiftUI

/// Formulario propio + Keychain; la sesión, el render y la entrada (incluidos
/// los gestos nativos de «Compartir pantalla» de Apple) los pone rootshellVNC.
struct ContentView: View {
    @State private var session: VNCSession
    @State private var clipboardSynchronizer: VNCClipboardSynchronizer

    init() {
        // High Performance: HEVC de baja latencia por UDP (Tailscale lo lleva
        // bien) y escritorio virtual con la relación de aspecto del iPad.
        // Si la red no da para UDP, la propia librería cae a modo Standard.
        var configuration = VNCConfiguration(
            videoQualityMode: .adaptive,
            displaySizingMode: .matchClient
        )
        // 1024x712 en vez de los 1184x824 del iPad: todo se ve ~16 % más
        // grande y tocable, a cambio de ver algo menos contenido.
        configuration.fixedVirtualDisplayPointSize = CGSize(width: 1024, height: 712)
        let session = VNCSession(configuration: configuration)
        self._session = State(initialValue: session)
        self._clipboardSynchronizer = State(
            initialValue: VNCClipboardSynchronizer(session: session))
    }

    var body: some View {
        switch session.connectionState {
        case .idle, .disconnected, .failed:
            ConnectionView(session: session)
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
                initialPointerMode: .direct,
                touchGestures: RemoteTouchGestureConfiguration(holdDuration: 0.2)
            )
            .ignoresSafeArea()
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
        }
    }
}

// MARK: - Pantalla de conexión

private struct ConnectionView: View {
    let session: VNCSession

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
    private var failureReason: String? {
        if case .failed(let reason) = session.connectionState { return reason }
        return nil
    }

    var body: some View {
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

            if let failureReason {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Sin conexión", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                    Text(failureReason)
                        .font(.footnote)
                    Text("Comprueba que el Mac esté despierto, con «Compartir pantalla» activado y visible en Tailscale.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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

            Text("La contraseña se guarda en el Keychain de este iPad. En el Mac: Ajustes → General → Compartir → «Compartir pantalla» activado y tu usuario con permiso.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { password = Keychain.load(account: account) ?? password }
        .onChange(of: account) { _, newAccount in
            password = Keychain.load(account: newAccount) ?? ""
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.roundedBorder)
    }

    private func connect() {
        guard canConnect else { return }
        let credentials = VNCCredentials(
            host: host.trimmingCharacters(in: .whitespaces),
            port: UInt16(port),
            password: password,
            username: username
        )
        Keychain.save(password: password, account: account)
        Task { try? await session.connect(credentials: credentials) }
    }

}
