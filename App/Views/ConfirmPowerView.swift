import LocalAuthentication
import RackPulseCore
import SwiftUI

struct ConfirmPowerView: View {
    let server: ServerProfile
    let action: PowerAction
    let onConfirm: () -> Void
    let onCancel: () -> Void

    @State private var authError: String?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: action.systemImage)
                .font(.system(size: 48))
                .foregroundStyle(action == .shutdown ? .red : .orange)

            Text("\(action.title) \(server.name)?")
                .font(.title2.bold())

            Text("Host: \(server.host):\(server.port)")
                .font(.subheadline.monospaced())
                .foregroundStyle(.secondary)

            if let authError {
                Text(authError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 12) {
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                Button("Authenticate & \(action.title)") {
                    authenticateAndRun()
                }
                .buttonStyle(.borderedProminent)
                .tint(action == .shutdown ? .red : .orange)
            }
        }
        .padding(28)
        .frame(minWidth: 300)
    }

    private func authenticateAndRun() {
        let context = LAContext()
        var error: NSError?
        let reason = "Confirm \(action.title.lowercased()) on \(server.name)"

        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, evalError in
                Task { @MainActor in
                    if success {
                        onConfirm()
                    } else {
                        authError = evalError?.localizedDescription ?? "Authentication cancelled."
                    }
                }
            }
        } else {
            onConfirm()
        }
    }
}
