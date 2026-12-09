import Testing
@testable import KitPlayerUI

@Test func clockFormatsMinutesAndSeconds() {
    #expect(TimeFormatter.clock(0) == "0:00")
    #expect(TimeFormatter.clock(7) == "0:07")
    #expect(TimeFormatter.clock(187) == "3:07")
    #expect(TimeFormatter.clock(3661) == "1:01:01")
}

@Test func clockGuardsNonFiniteAndNegativeInput() {
    #expect(TimeFormatter.clock(-5) == "0:00")
    #expect(TimeFormatter.clock(.nan) == "0:00")
    #expect(TimeFormatter.clock(.infinity) == "0:00")
}

@Test func accessibilityClockUsesWords() {
    #expect(TimeFormatter.accessibilityClock(0) == "0 秒")
    #expect(TimeFormatter.accessibilityClock(45) == "45 秒")
    #expect(TimeFormatter.accessibilityClock(187) == "3 分 7 秒")
}
