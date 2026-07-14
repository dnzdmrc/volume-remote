import Foundation
import Testing
@testable import VolumeRemoteShared

private func roundTrip<T: Codable>(_ value: T) throws -> T {
    try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
}

// MARK: - RemoteCommand

@Suite struct RemoteCommandTests {
    @Test func volumeGet() throws {
        guard case .volumeGet = try roundTrip(RemoteCommand.volumeGet) else {
            Issue.record("wrong case"); return
        }
    }

    @Test func volumeSet() throws {
        guard case let .volumeSet(v) = try roundTrip(RemoteCommand.volumeSet(value: 42)) else {
            Issue.record("wrong case"); return
        }
        #expect(v == 42)
    }

    @Test func volumeAdjust() throws {
        guard case let .volumeAdjust(d) = try roundTrip(RemoteCommand.volumeAdjust(delta: -5)) else {
            Issue.record("wrong case"); return
        }
        #expect(d == -5)
    }

    @Test func volumeToggleMute() throws {
        guard case .volumeToggleMute = try roundTrip(RemoteCommand.volumeToggleMute) else {
            Issue.record("wrong case"); return
        }
    }

    @Test func mediaPlay() throws {
        guard case .mediaPlay = try roundTrip(RemoteCommand.mediaPlay) else {
            Issue.record("wrong case"); return
        }
    }

    @Test func mediaPause() throws {
        guard case .mediaPause = try roundTrip(RemoteCommand.mediaPause) else {
            Issue.record("wrong case"); return
        }
    }

    @Test func mediaTogglePlayPause() throws {
        guard case .mediaTogglePlayPause = try roundTrip(RemoteCommand.mediaTogglePlayPause) else {
            Issue.record("wrong case"); return
        }
    }

    @Test func ping() throws {
        guard case .ping = try roundTrip(RemoteCommand.ping) else {
            Issue.record("wrong case"); return
        }
    }
}

// MARK: - RemoteEnvelope.Payload

@Suite struct PayloadTests {
    @Test func commandPayload() throws {
        guard case let .command(cmd) = try roundTrip(RemoteEnvelope.Payload.command(.volumeSet(value: 50))),
              case let .volumeSet(v) = cmd else {
            Issue.record("wrong case"); return
        }
        #expect(v == 50)
    }

    @Test func volumeStatePayload() throws {
        let state = VolumeState(volume: 75, muted: false, isPlaying: true)
        guard case let .volumeState(s) = try roundTrip(RemoteEnvelope.Payload.volumeState(state)) else {
            Issue.record("wrong case"); return
        }
        #expect(s.volume == 75)
        #expect(s.muted == false)
        #expect(s.isPlaying == true)
    }

    @Test func ackPayload() throws {
        let id = UUID()
        guard case let .ack(a) = try roundTrip(RemoteEnvelope.Payload.ack(CommandAck(commandId: id, success: true))) else {
            Issue.record("wrong case"); return
        }
        #expect(a.commandId == id)
        #expect(a.success == true)
    }

    @Test func errorPayload() throws {
        guard case let .error(e) = try roundTrip(RemoteEnvelope.Payload.error(RemoteError(commandId: nil, message: "Unauthorized"))) else {
            Issue.record("wrong case"); return
        }
        #expect(e.commandId == nil)
        #expect(e.message == "Unauthorized")
    }

    @Test func pairedPayload() throws {
        let proof = Data(repeating: 0xAB, count: 32)
        guard case let .paired(tok, retProof) = try roundTrip(RemoteEnvelope.Payload.paired(sessionToken: "test-token", serverProof: proof)) else {
            Issue.record("wrong case"); return
        }
        #expect(tok == "test-token")
        #expect(retProof == proof)
    }
}

// MARK: - RemoteEnvelope

@Suite struct EnvelopeTests {
    @Test func idPreserved() throws {
        let id = UUID()
        let env = RemoteEnvelope(id: id, payload: .command(.volumeGet))
        #expect(try roundTrip(env).id == id)
    }

    @Test func sessionTokenPreserved() throws {
        let env = RemoteEnvelope(id: UUID(), payload: .command(.ping), sessionToken: "tok-abc")
        #expect(try roundTrip(env).sessionToken == "tok-abc")
    }

    @Test func nilSessionTokenPreserved() throws {
        let env = RemoteEnvelope(id: UUID(), payload: .command(.ping))
        #expect(try roundTrip(env).sessionToken == nil)
    }
}

// MARK: - VolumeState backward compat

@Suite struct VolumeStateTests {
    @Test func isPlayingDefaultsFalseWhenMissing() throws {
        let json = Data(#"{"volume":60,"muted":false}"#.utf8)
        let state = try JSONDecoder().decode(VolumeState.self, from: json)
        #expect(state.volume == 60)
        #expect(state.muted == false)
        #expect(state.isPlaying == false)
    }

    @Test func isPlayingRoundTrips() throws {
        let state = VolumeState(volume: 50, muted: true, isPlaying: true)
        #expect(try roundTrip(state).isPlaying == true)
    }
}
