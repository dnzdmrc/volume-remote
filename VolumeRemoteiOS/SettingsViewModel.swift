import Combine
import Foundation
import UIKit
import VolumeRemoteShared
import VolumeRemoteViewModel
import Darwin

struct IOSDiagnosticsReport {
    let iosDeviceModel: String
    let iosSystemVersion: String
    let iosAppMemoryMB: UInt64
    let iosBatteryLevel: Float
    let iosBatteryState: BatteryState
    let iosThermalState: MacDiagnosticsReport.ThermalState
    let iosLowPowerMode: Bool
    let iosProcessorCount: Int
    let iosPhysicalMemoryMB: UInt64
    let iosUptimeSeconds: Double
    let iosCollectedAt: Date

    enum BatteryState: String {
        case unknown, unplugged, charging, full
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    @Published var iosSnapshot: IOSDiagnosticsReport?
    @Published var macSnapshot: MacDiagnosticsReport?
    @Published var state: LoadState = .idle

    @Published var mirrorMode: Bool {
        didSet { UserDefaults.standard.set(mirrorMode, forKey: "mirrorMode") }
    }

    private let remote: any SystemControlling

    init(remote: any SystemControlling) {
        self.mirrorMode = UserDefaults.standard.bool(forKey: "mirrorMode")
        self.remote = remote
    }

    func collect() {
        guard state != .loading else { return }
        state = .loading
        iosSnapshot = Self.collectIOS()

        Task {
            do {
                let report = try await withDiagTimeout(seconds: 5) {
                    try await self.remote.diagnosticsGet()
                }
                self.macSnapshot = report
                self.state = .loaded
            } catch RemoteControllerError.disconnected, RemoteControllerError.notPaired {
                self.macSnapshot = nil
                self.state = .failed("Mac not connected. Connect and try again.")
            } catch RemoteControllerError.timedOut {
                self.macSnapshot = nil
                self.state = .failed("Mac request timed out.")
            } catch {
                self.macSnapshot = nil
                self.state = .failed("Mac request failed: \(error.localizedDescription)")
            }
        }
    }

    private static func collectIOS() -> IOSDiagnosticsReport {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let pi = ProcessInfo.processInfo
        return IOSDiagnosticsReport(
            iosDeviceModel: machineIdentifier(),
            iosSystemVersion: device.systemVersion,
            iosAppMemoryMB: residentSetSizeMB(),
            iosBatteryLevel: device.batteryLevel,
            iosBatteryState: mapBatteryState(device.batteryState),
            iosThermalState: mapThermal(pi.thermalState),
            iosLowPowerMode: pi.isLowPowerModeEnabled,
            iosProcessorCount: pi.activeProcessorCount,
            iosPhysicalMemoryMB: pi.physicalMemory / 1024 / 1024,
            iosUptimeSeconds: pi.systemUptime,
            iosCollectedAt: Date()
        )
    }

    private static func residentSetSizeMB() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size
        )
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? UInt64(info.resident_size) / 1024 / 1024 : 0
    }

    private static func machineIdentifier() -> String {
        var sys = utsname()
        uname(&sys)
        return withUnsafePointer(to: &sys.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }

    private static func mapBatteryState(_ s: UIDevice.BatteryState) -> IOSDiagnosticsReport.BatteryState {
        switch s {
        case .unknown:    return .unknown
        case .unplugged:  return .unplugged
        case .charging:   return .charging
        case .full:       return .full
        @unknown default: return .unknown
        }
    }

    private static func mapThermal(_ s: ProcessInfo.ThermalState) -> MacDiagnosticsReport.ThermalState {
        switch s {
        case .nominal:    return .nominal
        case .fair:       return .fair
        case .serious:    return .serious
        case .critical:   return .critical
        @unknown default: return .nominal
        }
    }
}

private func withDiagTimeout<T: Sendable>(
    seconds: Double,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw RemoteControllerError.timedOut
        }
        guard let first = try await group.next() else {
            throw RemoteControllerError.timedOut
        }
        group.cancelAll()
        return first
    }
}
