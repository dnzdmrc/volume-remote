import Foundation
import Testing
@testable import VolumeRemoteShared

@Suite struct ProtocolTests {
    @Test func volumeClampLow() {
        let clamped = max(0, min(100, -5))
        #expect(clamped == 0)
    }

    @Test func volumeClampHigh() {
        let clamped = max(0, min(100, 120))
        #expect(clamped == 100)
    }

    @Test func envelopeRoundTrips() throws {
        let env = RemoteEnvelope(id: UUID(), payload: .command(.volumeGet))
        let data = try JSONEncoder().encode(env)
        let decoded = try JSONDecoder().decode(RemoteEnvelope.self, from: data)
        #expect(decoded.id == env.id)
    }
}
