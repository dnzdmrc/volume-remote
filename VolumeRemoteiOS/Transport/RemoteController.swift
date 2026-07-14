import Foundation
import UIKit
import CryptoKit
import VolumeRemoteShared
import VolumeRemoteTransport
import VolumeRemoteViewModel

@MainActor
final class RemoteController: NSObject, RemoteControlling {
    let client: iOSTransportClient
    var onAuthenticated: (() -> Void)?
    var onPinRequired: ((_ macName: String) -> Void)?
    var onPinAccepted: (() -> Void)?
    var onPinRejected: ((_ macName: String, _ attemptsRemaining: Int) -> Void)?
    var onPinLocked: ((_ macName: String) -> Void)?
    var onPinResponseTimeout: ((_ macName: String) -> Void)?
    var currentPeerDisplayName: String = ""

    private let coordinator = ClientPairingCoordinator()
    private var pendingContinuations: [UUID: CheckedContinuation<RemoteEnvelope, Error>] = [:]
    private var pendingTimeouts: [UUID: Task<Void, Never>] = [:]
    private var pinResponseTimeoutTask: Task<Void, Never>?

    var sessionToken: String? { coordinator.sessionToken }

    init(displayName: String = ProcessInfo.processInfo.hostName) {
        client = iOSTransportClient(displayName: displayName)
        super.init()
        coordinator.deviceID = { PairingManager.shared.myDeviceID }
        coordinator.deviceName = { UIDevice.current.name }
        coordinator.lookupSecret = { macID in PairingManager.shared.sharedSecret(for: macID) }
        client.onResponse = { [weak self] envelope in
            self?.handleResponse(envelope)
        }
    }

    private func handleResponse(_ envelope: RemoteEnvelope) {
        let peerName = currentPeerDisplayName
        let effects = coordinator.handle(
            payload: envelope.payload,
            peerName: peerName,
            protocolVersion: envelope.protocolVersion
        )
        for effect in effects {
            switch effect {
            case .sendPinSubmit(let pin, let deviceID, let name, let response):
                let outbound = RemoteEnvelope(
                    payload: .pinSubmit(pin: pin, deviceID: deviceID, deviceName: name, response: response)
                )
                do {
                    try client.send(outbound)
                    startPinResponseTimeout()
                } catch {
                    cancelPinResponseTimeout()
                    onPinResponseTimeout?(peerName)
                }

            case .notifyPinRequired(let macName):
                onPinRequired?(macName)

            case .notifyPinAccepted:
                cancelPinResponseTimeout()
                onPinAccepted?()

            case .notifyAuthenticated(let token, let macID, let wifiMAC, let deviceSecret):
                cancelPinResponseTimeout()
                if PairingManager.shared.isTrusted(macID: macID) {
                    // Re-auth: only update if a fresh secret arrived.
                    if !deviceSecret.isEmpty {
                        PairingManager.shared.updateSecret(deviceSecret, for: macID)
                    }
                    PairingManager.shared.updateMAC(wifiMAC, for: macID)
                    PairingManager.shared.updateDisplayName(peerName, for: macID)
                } else {
                    PairingManager.shared.save(PairingManager.TrustedMac(
                        macID: macID,
                        peerDisplayName: peerName,
                        wifiMACAddress: wifiMAC,
                        pairedAt: Date(),
                        sharedSecret: deviceSecret
                    ))
                }
                onAuthenticated?()

            case .notifyPinRejected(let remaining):
                cancelPinResponseTimeout()
                onPinRejected?(peerName, remaining)

            case .notifyPinLocked:
                cancelPinResponseTimeout()
                onPinLocked?(peerName)

            case .notifyResyncRequired:
                cancelPinResponseTimeout()
                if case .challenged(_, let macID) = coordinator.phase {
                    PairingManager.shared.clearSecret(for: macID)
                }
                onPinRequired?(peerName)

            case .protocolViolation:
                // Coordinator already reset to idle; cancel any pending timeout.
                cancelPinResponseTimeout()
            }
        }

        // Route non-pairing responses to waiting continuations.
        switch envelope.payload {
        case .macInfo, .pinChallenge, .pinAccepted, .paired, .pinRejected, .pinLocked, .pinResyncRequired:
            return
        default:
            break
        }
        guard let continuation = pendingContinuations.removeValue(forKey: envelope.id) else { return }
        pendingTimeouts.removeValue(forKey: envelope.id)?.cancel()
        if case .error(let err) = envelope.payload {
            continuation.resume(throwing: RemoteControllerError.serverError(err.message))
        } else {
            continuation.resume(returning: envelope)
        }
    }

    func submitPIN(_ pin: String) {
        let peerName = currentPeerDisplayName
        let effects = coordinator.submitPIN(pin)
        for effect in effects {
            if case .sendPinSubmit(let p, let deviceID, let name, let response) = effect {
                let outbound = RemoteEnvelope(
                    payload: .pinSubmit(pin: p, deviceID: deviceID, deviceName: name, response: response)
                )
                do {
                    try client.send(outbound)
                    startPinResponseTimeout()
                } catch {
                    cancelPinResponseTimeout()
                    onPinResponseTimeout?(peerName)
                }
            }
        }
    }

    /// If the Mac never answers a PIN submit (e.g. its MPC session died while the
    /// user was typing), surface a retryable failure instead of hanging forever.
    private func startPinResponseTimeout(seconds: Double = 10) {
        pinResponseTimeoutTask?.cancel()
        pinResponseTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.pinResponseTimeoutTask = nil
            self.onPinResponseTimeout?(self.currentPeerDisplayName)
        }
    }

    private func cancelPinResponseTimeout() {
        pinResponseTimeoutTask?.cancel()
        pinResponseTimeoutTask = nil
    }

    /// Full reset on disconnect — clears all pending handshake state so the next
    /// session starts clean. Failing to do this leaks stale nonce/secret fields
    /// into the next peer connection, enabling state-confusion attacks.
    func handleDisconnect() {
        coordinator.reset()
        cancelPinResponseTimeout()
        for id in Array(pendingContinuations.keys) {
            cancelPendingRequest(id: id, error: RemoteControllerError.disconnected)
        }
    }

    private func cancelPendingRequest(id: UUID, error: Error = RemoteControllerError.disconnected) {
        guard let continuation = pendingContinuations.removeValue(forKey: id) else { return }
        pendingTimeouts.removeValue(forKey: id)?.cancel()
        continuation.resume(throwing: error)
    }

    private func sendAndWait(command: RemoteCommand, reliable: Bool = true, timeoutSec: Double = 8) async throws -> RemoteEnvelope {
        guard let sessionToken else { throw RemoteControllerError.notPaired }
        let envelope = RemoteEnvelope(payload: .command(command), sessionToken: sessionToken)
        let id = envelope.id
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                pendingContinuations[id] = continuation
                if Task.isCancelled {
                    cancelPendingRequest(id: id)
                    return
                }
                do {
                    try client.send(envelope, reliable: reliable)
                } catch {
                    pendingContinuations.removeValue(forKey: id)
                    continuation.resume(throwing: error)
                    return
                }
                let timeoutTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeoutSec * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    self?.cancelPendingRequest(id: id, error: RemoteControllerError.timedOut)
                }
                pendingTimeouts[id] = timeoutTask
            }
        }, onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelPendingRequest(id: id, error: RemoteControllerError.cancelled)
            }
        })
    }

    func volumeGet() async throws -> VolumeState {
        let reply = try await sendAndWait(command: .volumeGet)
        guard case .volumeState(let s) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return s
    }

    func volumeSet(_ value: Int) async throws -> VolumeState {
        let reply = try await sendAndWait(command: .volumeSet(value: value))
        guard case .volumeState(let s) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return s
    }

    func volumeAdjust(delta: Int) async throws -> VolumeState {
        let reply = try await sendAndWait(command: .volumeAdjust(delta: delta))
        guard case .volumeState(let s) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return s
    }

    func volumeToggleMute() async throws -> VolumeState {
        let reply = try await sendAndWait(command: .volumeToggleMute)
        guard case .volumeState(let s) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return s
    }

    func mediaPlay() async throws { _ = try await sendAndWait(command: .mediaPlay) }
    func mediaPause() async throws { _ = try await sendAndWait(command: .mediaPause) }
    func mediaTogglePlayPause() async throws { _ = try await sendAndWait(command: .mediaTogglePlayPause) }
    func mediaRewindTen() async throws { _ = try await sendAndWait(command: .mediaRewindTen) }
    func mediaForwardTen() async throws { _ = try await sendAndWait(command: .mediaForwardTen) }

    func ping() async throws {
        _ = try await sendAndWait(command: .ping, timeoutSec: 3)
    }

    func diagnosticsGet() async throws -> MacDiagnosticsReport {
        let reply = try await sendAndWait(command: .diagnosticsGet, timeoutSec: 6)
        guard case .diagnosticsReport(let r) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return r
    }

    func keyCode(_ code: Int, modifiers: Int) async throws {
        _ = try await sendAndWait(command: .keyCode(code: code, modifiers: modifiers))
    }

    func runningAppsGet() async throws -> [RunningApp] {
        let reply = try await sendAndWait(command: .runningAppsGet)
        guard case .runningApps(let apps) = reply.payload else { throw RemoteControllerError.unexpectedResponse }
        return apps
    }

    func appActivate(bundleID: String) async throws {
        _ = try await sendAndWait(command: .appActivate(bundleID: bundleID))
    }

    func appQuit(bundleID: String) async throws {
        _ = try await sendAndWait(command: .appQuit(bundleID: bundleID))
    }

    func appLaunch(_ app: AppTarget) async throws {
        _ = try await sendAndWait(command: .appLaunch(app: app))
    }

    func cursorMove(dx: Float, dy: Float) async throws {
        guard let sessionToken else { return }
        let cmd = RemoteCommand.cursorMove(dx: dx, dy: dy)
        let envelope = RemoteEnvelope(payload: .command(cmd), sessionToken: sessionToken)
        try client.send(envelope, reliable: false)
    }

    func cursorLeftClick() async throws {
        _ = try await sendAndWait(command: .cursorLeftClick)
    }

    func cursorRightClick() async throws {
        _ = try await sendAndWait(command: .cursorRightClick)
    }

    func cursorScroll(dy: Float) async throws {
        guard let sessionToken else { return }
        let cmd = RemoteCommand.cursorScroll(dy: dy)
        let envelope = RemoteEnvelope(payload: .command(cmd), sessionToken: sessionToken)
        try client.send(envelope, reliable: false)
    }

    func typeText(_ text: String) async throws {
        _ = try await sendAndWait(command: .typeText(text: text))
    }

    func wakeDisplay() async throws {
        _ = try await sendAndWait(command: .wakeDisplay)
    }

    /// Execute any RemoteCommand — used by the widget command drain path.
    func execute(_ command: RemoteCommand) async throws {
        switch command {
        case .volumeAdjust(let delta): _ = try await volumeAdjust(delta: delta)
        case .volumeSet(let value):   _ = try await volumeSet(value)
        case .volumeToggleMute:       _ = try await volumeToggleMute()
        case .mediaPlay:              try await mediaPlay()
        case .mediaPause:             try await mediaPause()
        case .mediaTogglePlayPause:   try await mediaTogglePlayPause()
        case .mediaRewindTen:         try await mediaRewindTen()
        case .mediaForwardTen:        try await mediaForwardTen()
        default:                      _ = try await sendAndWait(command: command)
        }
    }
}
