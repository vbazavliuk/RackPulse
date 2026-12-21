import RackPulseCore
import SwiftUI

struct AddServerManualView: View {
    @Bindable var viewModel: ServerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var host = ""
    @State private var portText = "7311"
    @State private var useHTTPS = false
    @State private var backend: ServerBackend = .rackPulseAgent
    @State private var powerPolicy: PowerPolicy = .twoStepWidget
    @State private var username = "root"
    @State private var apiToken = ""
    @State private var sshPassword = ""
    @State private var sshPrivateKey = ""
    @State private var generatedKey: GeneratedSSHKeyPair?
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    TextField("Display Name (e.g. Homelab)", text: $name)
                    TextField("Host / IP / Tailscale IP", text: $host)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                    Picker("Backend", selection: $backend) {
                        ForEach(ServerBackend.allCases) { b in
                            Text(b.displayName).tag(b)
                        }
                    }
                    .onChange(of: backend) { _, newValue in
                        portText = "\(newValue.defaultPort)"
                    }
                    TextField("Port", text: $portText)
                    if backend != .ssh {
                        Toggle("Use HTTPS / TLS", isOn: $useHTTPS)
                    }
                }

                Section("Authentication") {
                    if backend == .ssh {
                        TextField("SSH Username", text: $username)
                        SecureField("SSH Password (optional)", text: $sshPassword)
                        TextEditor(text: $sshPrivateKey)
                            .frame(minHeight: 70)
                            .font(.caption.monospaced())
                        Button("Generate Ed25519 Keypair") {
                            let pair = SSHKeyGenerator.generateEd25519()
                            generatedKey = pair
                            sshPrivateKey = pair.privateKeyBase64
                        }
                        if let pair = generatedKey {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Add to ~/.ssh/authorized_keys:").font(.caption).foregroundStyle(.secondary)
                                Text(pair.publicKeyAuthorized)
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                    } else {
                        SecureField("API / Bearer Token", text: $apiToken)
                    }
                }

                Section("Widget Power Safety") {
                    Picker("Power Policy", selection: $powerPolicy) {
                        ForEach(PowerPolicy.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                    if let saveError {
                        Text(saveError).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Server")
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 420)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let profile = ServerProfile(
                            name: name.isEmpty ? host : name,
                            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                            port: Int(portText) ?? backend.defaultPort,
                            useHTTPS: useHTTPS,
                            backend: backend,
                            username: backend == .ssh ? username : nil,
                            powerPolicy: powerPolicy
                        )
                        let secret = ServerSecret(
                            apiToken: apiToken.isEmpty ? nil : apiToken,
                            sshPassword: sshPassword.isEmpty ? nil : sshPassword,
                            sshPrivateKeyPEM: sshPrivateKey.isEmpty ? nil : sshPrivateKey
                        )
                        do {
                            try viewModel.saveServer(profile, secret: secret)
                            Task { await viewModel.refreshAll() }
                            dismiss()
                        } catch {
                            saveError = error.localizedDescription
                        }
                    }
                    .disabled(host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct AddServerQRView: View {
    @Bindable var viewModel: ServerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var uriText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Paste Pairing URI from `rackpulse-agent pair`") {
                    TextField("", text: $uriText, prompt: Text("rackpulse://add?v=1&..."), axis: .vertical)
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                        .font(.caption.monospaced())
                        .lineLimit(3...6)
                    if let errorMessage {
                        Text(errorMessage).font(.caption).foregroundStyle(.red)
                    }
                }
                Section {
                    Text("Run `rackpulse-agent pair` on your server to print a QR code and pairing URI. On iPhone you can also scan the QR code with the built-in Camera app — it opens RackPulse automatically via `rackpulse://`.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("QR / URI Pairing")
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 260)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        do {
                            let parsed = try QRPayloadParser.parse(uriText)
                            try viewModel.saveServer(parsed.profile, secret: parsed.secret)
                            Task { await viewModel.refreshAll() }
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(uriText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct DiscoverServersView: View {
    @Bindable var viewModel: ServerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var bonjour = BonjourDiscovery()
    @State private var lanServers: [DiscoveredServer] = []
    @State private var tailscaleToken = ""
    @State private var tailscaleServers: [DiscoveredServer] = []
    @State private var isLoadingTailscale = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Local Network (Bonjour / mDNS)") {
                    if lanServers.isEmpty {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Scanning for _rackpulse._tcp and _ssh._tcp...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(lanServers) { item in
                            DiscoveredRow(item: item) {
                                addDiscovered(item)
                            }
                        }
                    }
                }

                Section("Tailscale Tailnet") {
                    HStack {
                        SecureField("Tailscale Read-Only API Token", text: $tailscaleToken)
                        Button("Load") {
                            Task { await loadTailscale() }
                        }
                        .disabled(tailscaleToken.isEmpty || isLoadingTailscale)
                    }
                    if let errorText {
                        Text(errorText).font(.caption).foregroundStyle(.red)
                    }
                    ForEach(tailscaleServers) { item in
                        DiscoveredRow(item: item) {
                            addDiscovered(item)
                        }
                    }
                }
            }
            .navigationTitle("Discover Servers")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                bonjour.start { found in
                    Task { @MainActor in
                        lanServers = found
                    }
                }
            }
            .onDisappear {
                bonjour.stop()
            }
        }
    }

    private func loadTailscale() async {
        isLoadingTailscale = true
        errorText = nil
        defer { isLoadingTailscale = false }
        do {
            tailscaleServers = try await TailscaleDiscovery().fetchDevices(apiToken: tailscaleToken)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func addDiscovered(_ item: DiscoveredServer) {
        let profile = ServerProfile(
            name: item.name,
            host: item.host,
            port: item.port,
            backend: item.backend
        )
        do {
            try viewModel.saveServer(profile, secret: nil)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct DiscoveredRow: View {
    let item: DiscoveredServer
    let onAdd: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(item.name).font(.headline)
                Text("\(item.host):\(item.port) · \(item.backend.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Add", action: onAdd)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
    }
}
