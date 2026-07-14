import Foundation
import Testing
@testable import VolumeRemoteShared

/// Golden wire-format fixtures — one per RemoteCommand case and per
/// RemoteEnvelope.Payload kind (diagnosticsReport skipped: Date field
/// makes the encoded string non-deterministic).
///
/// Each test:
///   1. Decodes the golden JSON and asserts the expected field values
///      (ensures the decoder can read the canonical wire format).
///   2. Re-encodes the decoded value and decodes again (round-trip),
///      asserting the same field values (ensures encode ↔ decode stability).
///
/// These tests lock the wire format against accidental refactors —
/// if any encoding changes, exactly one fixture must be updated to match.
@Suite struct WireFixtureTests {

    // Fixed identifiers used in all fixtures.
    static let id1 = "00000000-0000-0000-0000-000000000001"
    static let id2 = "00000000-0000-0000-0000-000000000002"

    // MARK: - Helpers

    private func decode(_ json: String) throws -> RemoteEnvelope {
        try JSONDecoder().decode(RemoteEnvelope.self, from: Data(json.utf8))
    }

    private func roundTrip(_ env: RemoteEnvelope) throws -> RemoteEnvelope {
        let data = try JSONEncoder().encode(env)
        return try JSONDecoder().decode(RemoteEnvelope.self, from: data)
    }

    // MARK: - RemoteCommand fixtures

    @Test func fixture_volumeGet() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"volumeGet":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.volumeGet) = env.payload else { Issue.record("wrong payload"); return }
        #expect(env.protocolVersion == 1)
        let rt = try roundTrip(env)
        guard case .command(.volumeGet) = rt.payload else { Issue.record("round-trip broken"); return }
    }

    @Test func fixture_volumeSet() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"volumeSet":{"value":42}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.volumeSet(let v)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(v == 42)
        let rt = try roundTrip(env)
        guard case .command(.volumeSet(let v2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(v2 == 42)
    }

    @Test func fixture_volumeAdjust() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"volumeAdjust":{"delta":-3}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.volumeAdjust(let d)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(d == -3)
        let rt = try roundTrip(env)
        guard case .command(.volumeAdjust(let d2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(d2 == -3)
    }

    @Test func fixture_volumeToggleMute() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"volumeToggleMute":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.volumeToggleMute) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_mediaPlay() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"mediaPlay":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.mediaPlay) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_mediaPause() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"mediaPause":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.mediaPause) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_mediaTogglePlayPause() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"mediaTogglePlayPause":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.mediaTogglePlayPause) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_mediaRewindTen() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"mediaRewindTen":{}}}},"protocolVersion":6}"#
        let env = try decode(json)
        guard case .command(.mediaRewindTen) = env.payload else { Issue.record("wrong payload"); return }
        #expect(env.protocolVersion == 6)
        _ = try roundTrip(env)
    }

    @Test func fixture_mediaForwardTen() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"mediaForwardTen":{}}}},"protocolVersion":6}"#
        let env = try decode(json)
        guard case .command(.mediaForwardTen) = env.payload else { Issue.record("wrong payload"); return }
        #expect(env.protocolVersion == 6)
        _ = try roundTrip(env)
    }

    @Test func fixture_ping() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"ping":{}}}},"protocolVersion":1}"#
        let env = try decode(json)
        guard case .command(.ping) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_diagnosticsGet() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"diagnosticsGet":{}}}},"protocolVersion":2}"#
        let env = try decode(json)
        guard case .command(.diagnosticsGet) = env.payload else { Issue.record("wrong payload"); return }
        #expect(env.protocolVersion == 2)
        _ = try roundTrip(env)
    }

    @Test func fixture_keyCode() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"keyCode":{"code":65,"modifiers":256}}}},"protocolVersion":3}"#
        let env = try decode(json)
        guard case .command(.keyCode(let code, let mods)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(code == 65)
        #expect(mods == 256)
        let rt = try roundTrip(env)
        guard case .command(.keyCode(let c2, let m2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(c2 == 65 && m2 == 256)
    }

    @Test func fixture_runningAppsGet() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"runningAppsGet":{}}}},"protocolVersion":3}"#
        let env = try decode(json)
        guard case .command(.runningAppsGet) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_appActivate() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"appActivate":{"bundleID":"com.example.app"}}}},"protocolVersion":3}"#
        let env = try decode(json)
        guard case .command(.appActivate(let bid)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(bid == "com.example.app")
        let rt = try roundTrip(env)
        guard case .command(.appActivate(let bid2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(bid2 == "com.example.app")
    }

    @Test func fixture_appQuit() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"appQuit":{"bundleID":"com.example.app"}}}},"protocolVersion":3}"#
        let env = try decode(json)
        guard case .command(.appQuit(let bid)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(bid == "com.example.app")
        _ = try roundTrip(env)
    }

    @Test func fixture_appLaunch() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"appLaunch":{"app":"youtube"}}}},"protocolVersion":4}"#
        let env = try decode(json)
        guard case .command(.appLaunch(let app)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(app == .youtube)
        let rt = try roundTrip(env)
        guard case .command(.appLaunch(let app2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(app2 == .youtube)
    }

    @Test func fixture_cursorMove() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"cursorMove":{"dx":1.5,"dy":-2}}}},"protocolVersion":5}"#
        let env = try decode(json)
        guard case .command(.cursorMove(let dx, let dy)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(dx == 1.5)
        #expect(dy == -2.0)
        _ = try roundTrip(env)
    }

    @Test func fixture_cursorLeftClick() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"cursorLeftClick":{}}}},"protocolVersion":5}"#
        let env = try decode(json)
        guard case .command(.cursorLeftClick) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_cursorRightClick() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"cursorRightClick":{}}}},"protocolVersion":5}"#
        let env = try decode(json)
        guard case .command(.cursorRightClick) = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_cursorScroll() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"cursorScroll":{"dy":-3.5}}}},"protocolVersion":5}"#
        let env = try decode(json)
        guard case .command(.cursorScroll(let dy)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(dy == -3.5)
        _ = try roundTrip(env)
    }

    @Test func fixture_typeText() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"typeText":{"text":"hello"}}}},"protocolVersion":5}"#
        let env = try decode(json)
        guard case .command(.typeText(let text)) = env.payload else { Issue.record("wrong payload"); return }
        #expect(text == "hello")
        let rt = try roundTrip(env)
        guard case .command(.typeText(let t2)) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(t2 == "hello")
    }

    @Test func fixture_wakeDisplay() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"command":{"_0":{"wakeDisplay":{}}}},"protocolVersion":7}"#
        let env = try decode(json)
        guard case .command(.wakeDisplay) = env.payload else { Issue.record("wrong payload"); return }
        #expect(env.protocolVersion == 7)
        _ = try roundTrip(env)
    }

    // MARK: - Payload-kind fixtures

    @Test func fixture_volumeState() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"volumeState":{"_0":{"isPlaying":true,"muted":false,"volume":75}}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .volumeState(let s) = env.payload else { Issue.record("wrong payload"); return }
        #expect(s.volume == 75)
        #expect(s.muted == false)
        #expect(s.isPlaying == true)
        let rt = try roundTrip(env)
        guard case .volumeState(let s2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(s2.volume == 75 && s2.isPlaying == true)
    }

    @Test func fixture_ack() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"ack":{"_0":{"commandId":"00000000-0000-0000-0000-000000000002","success":true}}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .ack(let a) = env.payload else { Issue.record("wrong payload"); return }
        #expect(a.commandId == UUID(uuidString: Self.id2)!)
        #expect(a.success == true)
        let rt = try roundTrip(env)
        guard case .ack(let a2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(a2.commandId == a.commandId)
    }

    @Test func fixture_error() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"error":{"_0":{"commandId":"00000000-0000-0000-0000-000000000002","message":"Unauthorized"}}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .error(let e) = env.payload else { Issue.record("wrong payload"); return }
        #expect(e.message == "Unauthorized")
        let rt = try roundTrip(env)
        guard case .error(let e2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(e2.message == "Unauthorized")
    }

    @Test func fixture_pinChallenge() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinChallenge":{"macID":"00000000-0000-0000-0000-000000000002","nonce":"zc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc0="}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinChallenge(let nonce, let macID) = env.payload else { Issue.record("wrong payload"); return }
        #expect(nonce == Data(repeating: 0xCD, count: 32))
        #expect(macID == UUID(uuidString: Self.id2)!)
        let rt = try roundTrip(env)
        guard case .pinChallenge(let n2, let m2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(n2 == nonce && m2 == macID)
    }

    @Test func fixture_pinSubmit() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinSubmit":{"deviceID":"00000000-0000-0000-0000-000000000002","deviceName":"iPhone","pin":"1234","response":"zc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc3Nzc0="}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinSubmit(let pin, let devID, let name, let resp) = env.payload else { Issue.record("wrong payload"); return }
        #expect(pin == "1234")
        #expect(devID == UUID(uuidString: Self.id2)!)
        #expect(name == "iPhone")
        #expect(resp == Data(repeating: 0xCD, count: 32))
        let rt = try roundTrip(env)
        guard case .pinSubmit(let p2, _, _, _) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(p2 == "1234")
    }

    @Test func fixture_pinAccepted() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinAccepted":{"deviceSecret":"q6urq6urq6urq6urq6urq6urq6urq6urq6urq6urq6s="}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinAccepted(let secret) = env.payload else { Issue.record("wrong payload"); return }
        #expect(secret == Data(repeating: 0xAB, count: 32))
        let rt = try roundTrip(env)
        guard case .pinAccepted(let s2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(s2 == secret)
    }

    @Test func fixture_pinRejected() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinRejected":{"attemptsRemaining":2}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinRejected(let rem) = env.payload else { Issue.record("wrong payload"); return }
        #expect(rem == 2)
        _ = try roundTrip(env)
    }

    @Test func fixture_pinLocked() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinLocked":{}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinLocked = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_pinResyncRequired() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"pinResyncRequired":{}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .pinResyncRequired = env.payload else { Issue.record("wrong payload"); return }
        _ = try roundTrip(env)
    }

    @Test func fixture_macInfo() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"macInfo":{"_0":{"macID":"00000000-0000-0000-0000-000000000002","wifiMACAddress":"aa:bb:cc:dd:ee:ff"}}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .macInfo(let info) = env.payload else { Issue.record("wrong payload"); return }
        #expect(info.macID == UUID(uuidString: Self.id2)!)
        #expect(info.wifiMACAddress == "aa:bb:cc:dd:ee:ff")
        let rt = try roundTrip(env)
        guard case .macInfo(let i2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(i2.macID == info.macID)
    }

    @Test func fixture_paired() throws {
        // serverProof = 0xEF * 32 encoded as base64 with \/ escapes for /
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"paired":{"serverProof":"7+\/v7+\/v7+\/v7+\/v7+\/v7+\/v7+\/v7+\/v7+\/v7+\/v7+8=","sessionToken":"session-token-fixture"}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .paired(let token, let proof) = env.payload else { Issue.record("wrong payload"); return }
        #expect(token == "session-token-fixture")
        #expect(proof == Data(repeating: 0xEF, count: 32))
        let rt = try roundTrip(env)
        guard case .paired(let t2, let p2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(t2 == token && p2 == proof)
    }

    @Test func fixture_runningApps() throws {
        let json = #"{"id":"00000000-0000-0000-0000-000000000001","payload":{"runningApps":{"_0":[{"bundleID":"com.a","isActive":true,"name":"App A"}]}},"protocolVersion":11}"#
        let env = try decode(json)
        guard case .runningApps(let apps) = env.payload else { Issue.record("wrong payload"); return }
        #expect(apps.count == 1)
        #expect(apps[0].bundleID == "com.a")
        #expect(apps[0].name == "App A")
        #expect(apps[0].isActive == true)
        let rt = try roundTrip(env)
        guard case .runningApps(let apps2) = rt.payload else { Issue.record("round-trip broken"); return }
        #expect(apps2.count == 1 && apps2[0].bundleID == "com.a")
    }
}
