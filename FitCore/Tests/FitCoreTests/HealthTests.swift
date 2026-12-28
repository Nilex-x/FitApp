import Foundation
import Testing
@testable import FitCore

@Suite struct HealthTests {
    @Test func coeurSur8Ou16Bits() {
        #expect(HeartRatePacket.bpm([0x00, 72]) == 72)
        #expect(HeartRatePacket.bpm([0x01, 0x2C, 0x01]) == 300)
        #expect(HeartRatePacket.bpm([0x06, 80]) == 80)
    }
    @Test func paquetsInvalides() {
        #expect(HeartRatePacket.bpm([]) == nil)
        #expect(HeartRatePacket.bpm([0x00]) == nil)
        #expect(HeartRatePacket.bpm([0x01, 72]) == nil)
        #expect(HeartRatePacket.bpm([0x00, 0]) == nil)
        // Contact géré mais non détecté.
        #expect(HeartRatePacket.bpm([0x04, 72]) == nil)
    }
    @Test func sommeilSansDoubleCompte() {
        func interval(_ start: Double, _ end: Double) -> DateInterval {
            DateInterval(start: Date(timeIntervalSince1970: start), end: Date(timeIntervalSince1970: end))
        }
        #expect(Sleep.duration([interval(0, 100), interval(50, 150), interval(60, 70), interval(200, 210)]) == 160)
        #expect(Sleep.duration([]) == 0)
    }
}
