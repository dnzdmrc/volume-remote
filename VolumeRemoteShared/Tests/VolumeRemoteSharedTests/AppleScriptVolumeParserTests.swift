import Testing
import VolumeRemoteShared

@Suite struct AppleScriptVolumeParserTests {
    let parser = AppleScriptVolumeParser()

    @Test func happyPath() {
        let r = parser.parse("output volume:75, input volume:50, alert volume:100, output muted:false")
        #expect(r?.volume == 75)
        #expect(r?.muted == false)
    }

    @Test func mutedTrue() {
        let r = parser.parse("output volume:0, input volume:50, alert volume:100, output muted:true")
        #expect(r?.volume == 0)
        #expect(r?.muted == true)
    }

    @Test func emptyString() {
        #expect(parser.parse("") == nil)
    }

    @Test func missingOutputVolume() {
        #expect(parser.parse("input volume:50, output muted:false") == nil)
    }

    @Test func missingOutputMuted() {
        #expect(parser.parse("output volume:60, input volume:50") == nil)
    }

    @Test func malformedNoColon() {
        #expect(parser.parse("output volume 75, output muted false") == nil)
    }

    @Test func volumeBoundaries() {
        #expect(parser.parse("output volume:0, output muted:false")?.volume == 0)
        #expect(parser.parse("output volume:100, output muted:false")?.volume == 100)
    }
}
