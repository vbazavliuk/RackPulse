import Foundation
import Testing
@testable import RackPulseCore

@Suite("RackPulseCore Tests")
struct RackPulseCoreTests {

    @Test("Parse RackPulse Go Agent JSON telemetry")
    func parseAgentMetrics() throws {
        let json = """
        {
          "timestamp": "2026-12-21T17:00:00Z",
          "cpu_percent": 42.7,
          "cpu_temp_c": 51.5,
          "load_1": 1.12,
          "load_5": 0.95,
          "load_15": 0.80,
          "ram_used_bytes": 8589934592,
          "ram_total_bytes": 17179869184,
          "disk_used_bytes": 107374182400,
          "disk_total_bytes": 214748364800,
          "net_rx_bytes_per_sec": 2048000,
          "net_tx_bytes_per_sec": 512000,
          "uptime_seconds": 93600
        }
        """
        let id = UUID()
        let metrics = try RackPulseAgentProvider.parse(data: Data(json.utf8), serverID: id, latencyMs: 12)
        #expect(metrics.serverID == id)
        #expect(metrics.isOnline)
        #expect(metrics.cpuUsagePercent == 42.7)
        #expect(metrics.cpuTempCelsius == 51.5)
        #expect(metrics.loadAverage?.one == 1.12)
        #expect(Int(metrics.ramUsagePercent.rounded()) == 50)
        #expect(Int(metrics.diskUsagePercent.rounded()) == 50)
        #expect(metrics.uptimeSeconds == 93600)
        #expect(metrics.latencyMs == 12)
    }

    @Test("Parse SSH Linux telemetry output")
    func parseSSHMetrics() throws {
        let output = """
        CPU=27.4
        RAM_USED=4294967296
        RAM_TOTAL=17179869184
        DISK_USED=64424509440
        DISK_TOTAL=257698037760
        LOAD=0.45 0.50 0.55
        UPTIME=345600
        TEMP=46.8
        """
        let metrics = try LinuxMetricsParser.parse(output: output, serverID: UUID(), latencyMs: 35)
        #expect(metrics.cpuUsagePercent == 27.4)
        #expect(Int(metrics.ramUsagePercent.rounded()) == 25)
        #expect(Int(metrics.diskUsagePercent.rounded()) == 25)
        #expect(metrics.cpuTempCelsius == 46.8)
        #expect(metrics.loadAverage?.five == 0.50)
        #expect(metrics.uptimeSeconds == 345600)
    }

    @Test("Parse Glances, Beszel, and Netdata API fixtures")
    func parseThirdPartyAPIs() throws {
        let serverID = UUID()

        let glancesJSON = """
        {
          "cpu": {"total": 31.2},
          "mem": {"used": 4000000000, "total": 8000000000},
          "fs": [{"mnt_point": "/", "used": 50000000000, "size": 100000000000}],
          "load": {"min1": 0.4, "min5": 0.3, "min15": 0.2},
          "sensors": [{"type": "temperature_core", "value": 54.0}],
          "network": [{"interface_name": "eth0", "bytes_recv_rate_per_sec": 1000, "bytes_sent_rate_per_sec": 500}]
        }
        """
        let glances = try GlancesProvider.parse(data: Data(glancesJSON.utf8), serverID: serverID)
        #expect(glances.cpuUsagePercent == 31.2)
        #expect(Int(glances.ramUsagePercent.rounded()) == 50)
        #expect(glances.cpuTempCelsius == 54.0)
        #expect(glances.netRxBytesPerSec == 1000)

        let beszelJSON = """
        {
          "status": "up",
          "info": {"cpu": 18.5, "mp": 40.0, "m": 16.0, "dp": 60.0, "d": 200.0, "t": 44.0, "u": 7200}
        }
        """
        let beszel = try BeszelProvider.parse(data: Data(beszelJSON.utf8), serverID: serverID)
        #expect(beszel.isOnline)
        #expect(beszel.cpuUsagePercent == 18.5)
        #expect(Int(beszel.ramUsagePercent.rounded()) == 40)
        #expect(Int(beszel.diskUsagePercent.rounded()) == 60)

        let netdataJSON = """
        {
          "system.cpu": {"dimensions": {"user": {"value": 20.0}, "system": {"value": 5.5}, "iowait": {"value": 1.5}}},
          "system.ram": {"dimensions": {"used": {"value": 4096.0}, "free": {"value": 4096.0}, "cached": {"value": 0.0}, "buffers": {"value": 0.0}}},
          "disk_space._": {"dimensions": {"used": {"value": 75.0}, "avail": {"value": 25.0}}},
          "system.load": {"dimensions": {"load1": {"value": 1.0}, "load5": {"value": 0.9}, "load15": {"value": 0.8}}},
          "system.uptime": {"dimensions": {"uptime": {"value": 86400.0}}}
        }
        """
        let netdata = try NetdataProvider.parse(data: Data(netdataJSON.utf8), serverID: serverID)
        #expect(netdata.cpuUsagePercent == 27.0)
        #expect(Int(netdata.ramUsagePercent.rounded()) == 50)
        #expect(Int(netdata.diskUsagePercent.rounded()) == 75)
        #expect(netdata.uptimeSeconds == 86400)
    }

    @Test("2-step PowerGuard Arm -> Confirm state machine and 8s TTL")
    func powerGuardTransitions() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("rp_test_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppGroupStore(directory: tempDir)
        let guardEngine = PowerGuard(store: store)
        let server = ServerProfile(name: "Homelab", host: "100.64.0.10", powerPolicy: .twoStepWidget)

        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        // First tap arms the action
        let first = try guardEngine.handleWidgetTap(server: server, action: .reboot, now: t0)
        if case .armed(let state) = first {
            #expect(state.action == .reboot)
            #expect(state.serverID == server.id)
        } else {
            Issue.record("Expected armed state on first tap")
        }

        // Second tap within 8s confirms execution
        let second = try guardEngine.handleWidgetTap(server: server, action: .reboot, now: t0.addingTimeInterval(3))
        #expect(second == .confirmedExecute)
        #expect(store.loadArmState(now: t0.addingTimeInterval(4)) == nil)

        // Arm again, then let it expire past 8s
        _ = try guardEngine.handleWidgetTap(server: server, action: .shutdown, now: t0.addingTimeInterval(10))
        let afterExpiry = try guardEngine.handleWidgetTap(server: server, action: .shutdown, now: t0.addingTimeInterval(20))
        if case .armed = afterExpiry {
            // Re-armed safely instead of executing
        } else {
            Issue.record("Expected re-arm after TTL expiration")
        }

        // Read-only server blocks taps
        var roServer = server
        roServer.powerPolicy = .readOnly
        #expect(try guardEngine.handleWidgetTap(server: roServer, action: .reboot, now: t0) == .blockedReadOnly)

        // Biometric policy returns deep link
        var bioServer = server
        bioServer.powerPolicy = .biometricApp
        let bioResult = try guardEngine.handleWidgetTap(server: bioServer, action: .shutdown, now: t0)
        if case .requiresBiometricApp(let url) = bioResult {
            #expect(url.scheme == "rackpulse")
        } else {
            Issue.record("Expected biometric deep link")
        }
    }

    @Test("QR pairing URI parse and export round-trip")
    func qrPayloadRoundTrip() throws {
        let uri = "rackpulse://add?v=1&name=Prod-EU&host=100.64.0.10&port=7311&type=agent&token=secret123&power=biometric"
        let parsed = try QRPayloadParser.parse(uri)
        #expect(parsed.profile.name == "Prod-EU")
        #expect(parsed.profile.host == "100.64.0.10")
        #expect(parsed.profile.port == 7311)
        #expect(parsed.profile.backend == .rackPulseAgent)
        #expect(parsed.profile.powerPolicy == .biometricApp)
        #expect(parsed.secret.apiToken == "secret123")

        let exported = QRPayloadParser.exportURI(for: parsed.profile, token: "secret123")
        let reparsed = try QRPayloadParser.parse(exported)
        #expect(reparsed.profile.host == parsed.profile.host)
        #expect(reparsed.secret.apiToken == "secret123")
    }

    @Test("Generate valid OpenSSH Ed25519 keypair")
    func generateEd25519Key() {
        let pair = SSHKeyGenerator.generateEd25519(comment: "valentin@rackpulse")
        #expect(pair.publicKeyAuthorized.hasPrefix("ssh-ed25519 "))
        #expect(pair.publicKeyAuthorized.hasSuffix(" valentin@rackpulse"))
        #expect(pair.fingerprintSHA256.hasPrefix("SHA256:"))
        #expect(!pair.privateKeyBase64.isEmpty)
    }
}
