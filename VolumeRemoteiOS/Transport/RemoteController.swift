import Foundation
import UIKit
import CryptoKit
import VolumeRemoteShared
import VolumeRemoteTransport
import VolumeRemoteViewModel

@MainActor
final class RemoteController: NSObject, RemoteControlling {
    let client: iOSTransportClient
    private(set) var sessionToken: String?
    var onAuthenticated: (() -> Void)?
    var onPinRequired: ((_ macName: String) -> Void)?
    var onPinAccepted: (() -> Void)?
    var onPinRejected: ((_ macName: String, _ attemptsRemaining: Int) -> Void)?
    var onPinLocked: ((_ macName: String) -> Void)?
    var onPinResponseTimeout: ((_ macName: String) -> Void)?
    var currentPeerDisplayName: String = ""
    private var pendingNonce: Data?
    private var pendingDeviceSecret: Data?
    private var pendingMacID: UUID?
    private var pendingWifiMAC: String?
    private var pendingContinuations: [UUID: CheckedContinuation<RemoteEnvelope, Error>] = [:]
    private var pendingTimeouts: [UUID: Task<Void, Never>] = [:]
    private var pinResponseTimeoutTask: Task<Void, Never>?

    init(displayName: String = ProcessInfo.processInfo.hostName) {
        client = iOSTransportClient(displayName: displayName)
        super.init()
        client.onResponse = { [weak self] envelope in
            self?.handleResponse(envelope)
        }
    }

    private func handleResponse(_ envelope: RemoteEnvelope) {
        switch envelope.payload {
        case .pinChallenge(let nonce, let macID):
            pendingNonce = nonce
            pendingMacID = macID
            let peerName = currentPeerDisplayName
            if let secret = PairingManager.shared.sharedSecret(for: macID) {
                let hmac = HMAC<SHA256>.authenticationCode(for: nonce, using: SymmetricKey(data: secret))
                sendPinSubmit(pin: "", response: Data(hmac))
            } else {
                onPinRequired?(peerName)
            }
            return

        case .pinResyncRequired:
            cancelPinResponseTimeout()
            let peerName = currentPeerDisplayName
            if let macID = pendingMacID {
                PairingManager.shared.clearSecret(for: macID)
            }
            onPinRequired?(peerName)
            return

        case .pinAccepted(let deviceSecret):
            cancelPinResponseTimeout()
            pendingDeviceSecret = deviceSecret
            onPinAccepted?()
            return

        case .pinRejected(let attemptsRemaining):
            cancelPinResponseTimeout()
            onPinRejected?(currentPeerDisplayName, attemptsRemaining)
            return

        case .pinLocked:
            cancelPinResponseTimeout()
            onPinLocked?(currentPeerDisplayName)
            return

        case .paired(let token):
            cancelPinResponseTimeout()
            if sessionToken == token {
                onAuthenticated?()
                return
            }
            guard sessionToken == nil else { return }
            sessionToken = token
            let peerName = currentPeerDisplayName
            if let macID = pendingMacID {
                if PairingManager.shared.isTrusted(macID: macID) {
                    // Resync: only update secret if we actually received a new one.
                    // Writing Data() here would corrupt the keychain entry and cause
                    // every subsequent silent HMAC auth to fail → pinResyncRequired loop.
                    if let secret = pendingDeviceSecret, !secret.isEmpty {
                        PairingManager.shared.updateSecret(secret, for: macID)
                    }
                    PairingManager.shared.updateMAC(pendingWifiMAC, for: macID)
                    PairingManager.shared.updateDisplayName(peerName, for: macID)
                } else {
                    // Fresh pair: only persist a non-empty secret.
                    // If pendingDeviceSecret is nil the Mac didn't send pinAccepted before
                    // paired (protocol violation) — save with empty and let resync fix it.
                    PairingManager.shared.save(PairingManager.TrustedMac(
                        macID: macID,
                        peerDisplayName: peerName,
                        wifiMACAddress: pendingWifiMAC,
                        pairedAt: Date(),
                        sharedSecret: pendingDeviceSecret ?? Data()
                    ))
                }
            }
            pendingDeviceSecret = nil
            pendingMacID = nil
            pendingWifiMAC = nil
            onAuthenticated?()
            return

        case .macInfo(let info):
            pendingMacID = info.macID
            pendingWifiMAC = info.wifiMACAddress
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
        sendPinSubmit(pin: pin, response: Data())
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

    private func sendPinSubmit(pin: String, response: Data) {
        let envelope = RemoteEnvelope(
            payload: .pinSubmit(
                pin: pin,
                deviceID: PairingManager.shared.myDeviceID,
                deviceName: UIDevice.current.name,
                response: response
            ),
            protocolVersion: RemoteEnvelope.currentVersion
        )
        do {
            try client.send(envelope)
            // The timer only makes sense once the submit actually left the
            // device; on send failure the retry surface fires immediately
            // instead, and no second timeout must follow it.
            startPinResponseTimeout()
        } catch {
            cancelPinResponseTimeout()
            onPinResponseTimeout?(currentPeerDisplayName)
        }
    }

    func handleDisconnect() {
        sessionToken = nil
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
        let envelope = RemoteEnvelope(payload: .command(command), sessionToken: sessionToken, protocolVersion: command.requiredProtocolVersion)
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
        let envelope = RemoteEnvelope(payload: .command(cmd), sessionToken: sessionToken, protocolVersion: cmd.requiredProtocolVersion)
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
        let envelope = RemoteEnvelope(payload: .command(cmd), sessionToken: sessionToken, protocolVersion: cmd.requiredProtocolVersion)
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
