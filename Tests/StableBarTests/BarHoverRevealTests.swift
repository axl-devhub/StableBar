import Foundation
import Testing
@testable import StableBar

@Suite struct BarHoverRevealTests {
    private let screen = CGRect(x: -1440, y: 200, width: 1440, height: 900)
    private let edge = CGPoint(x: -200, y: 1094)
    private let away = CGPoint(x: -200, y: 700)

    private var monitor: BarHoverStateMachine.Target {
        let frame = BarSettings().hoverFrame(height: 32, on: screen, menuBar: 0, nativeHeight: 24)
        return .init(screen: screen, bar: frame, bottom: false)
    }

    @Test func nativeRevealDelayStillReachesTheBarAndItStaysPutWhileTheMenuComesDown() {
        var delay = MenuBarHover(milliseconds: 1000, menuBars: [CGRect(x: -1440, y: 0, width: 1440, height: 24)])
        let held = delay.move(CGPoint(x: -200, y: 0), now: 0)
        let pointer = CGPoint(x: held.x, y: screen.maxY - held.y)
        var state = BarHoverStateMachine(target: monitor)
        #expect(state.handle(.moved(pointer)) == [.wait(0.07)])
        #expect(state.handle(.elapsed(pointer)) == [.reveal])
        #expect(monitor.bar.maxY == screen.maxY - 24)
        #expect(state.handle(.moved(CGPoint(x: -200, y: screen.maxY))) == [])
        #expect(state.handle(.moved(CGPoint(x: -200, y: 1080))) == [])
        #expect(state.handle(.moved(CGPoint(x: -200, y: 1050))) == [])
        #expect(state.handle(.moved(away)) == [.wait(0.15)])
        #expect(state.handle(.moved(CGPoint(x: -200, y: 1050))) == [.cancelWait])
        #expect(state.handle(.moved(away)) == [.wait(0.15)])
        #expect(state.handle(.elapsed(away)) == [.hide])
    }

    @Test func theNativeRowDoesNotDoubleAnOffsetOrMoveABarWhenAlwaysHideIsOn() {
        var bar = BarSettings()
        bar.offset = 45
        #expect(bar.hoverFrame(height: 32, on: screen, menuBar: 38, nativeHeight: 24).maxY == 1055)
        bar.belowMenuBar = true
        #expect(bar.hoverFrame(height: 32, on: screen, menuBar: 38, nativeHeight: 24).maxY == 1017)
        bar.hideMenuBar = true
        bar.belowMenuBar = false
        bar.offset = 0
        #expect(bar.hoverFrame(height: 32, on: screen, menuBar: 38, nativeHeight: 24).maxY == 1100)
    }

    @Test func crossingAStackedDisplayOrStoppingOverAHiddenWidgetDoesNotReveal() {
        var state = BarHoverStateMachine(target: monitor)
        #expect(state.handle(.moved(CGPoint(x: 1, y: 1099))) == [])
        #expect(state.handle(.moved(CGPoint(x: -200, y: 1060))) == [])
        #expect(state.handle(.moved(edge)) == [.wait(0.07)])
        #expect(state.handle(.moved(CGPoint(x: -200, y: 1101))) == [.cancelWait])
        #expect(state.handle(.moved(edge)) == [.wait(0.07)])
        #expect(state.handle(.elapsed(away)) == [.cancelWait])
    }

    @Test func bottomEdgeBelongsToTheScreenBelowAndTheOffsetLeadsIntoTheBar() {
        var bar = BarSettings()
        bar.position = .bottom
        bar.offset = 12
        let frame = bar.hoverFrame(height: 32, on: screen, menuBar: 38, nativeHeight: 24)
        let target = BarHoverStateMachine.Target(screen: screen, bar: frame, bottom: true)
        #expect(!target.reaches(CGPoint(x: -200, y: 200), revealed: false))
        #expect(target.reaches(CGPoint(x: -200, y: 201), revealed: false))
        #expect(target.reaches(CGPoint(x: -200, y: 208), revealed: true))
        #expect(target.reaches(CGPoint(x: -200, y: 244), revealed: true))
        #expect(!target.reaches(CGPoint(x: -200, y: 245), revealed: true))
    }

    @Test func focusAndPopupsRevealWithoutMouseMovementAndHoldIndependently() {
        var state = BarHoverStateMachine(target: monitor)
        #expect(state.handle(.hold(.keyboard, true, at: away)) == [.reveal])
        #expect(state.handle(.hold(.popup, true, at: away)) == [])
        #expect(state.handle(.hold(.keyboard, false, at: away)) == [])
        #expect(state.handle(.hold(.popup, false, at: away)) == [.wait(0.15)])
        #expect(state.handle(.hold(.themeTrial, true, at: away)) == [.cancelWait])
        #expect(state.handle(.hold(.themeTrial, false, at: away)) == [.wait(0.15)])
        #expect(state.handle(.elapsed(away)) == [.hide])
        #expect(state.handle(.hold(.popup, true, at: away)) == [.reveal])
    }

    @Test func contextMenuHoldsTheBarUntilTrackingEnds() {
        var state = BarHoverStateMachine(target: monitor)
        _ = state.handle(.moved(edge))
        _ = state.handle(.elapsed(edge))
        #expect(state.handle(.hold(.menu, true, at: edge)) == [])
        #expect(state.handle(.moved(away)) == [])
        #expect(state.handle(.hold(.menu, false, at: away)) == [.wait(0.15)])
        #expect(state.handle(.elapsed(away)) == [.hide])
    }

    @MainActor @Test func aProfileCanDisableAnIncludedDisplaySelection() throws {
        let fixture = try ThemeGalleryFixture(#"""
        {"includes":["bar.json"],"profiles":[{"name":"pin","when":{"app":"com.apple.TV"},
          "configuration":{"bar":{"revealOnHover":[]}}}],"widgets":[]}
        """#)
        defer { fixture.close() }
        try fixture.write(#"{"bar":{"revealOnHover":"external"}}"#, to: fixture.directory.appending(path: "bar.json"))
        var loader = ConfigurationLoader()
        let config = try loader.load(fixture.url)
        #expect(config.bar.revealOnHover == .groups(.external))
        let pinned = try loader.load(fixture.url, context: ConfigurationContext(app: "com.apple.TV"))
        #expect(pinned.bar.revealOnHover == .groups(.ids([])))
    }

    @Test func aSelectedMonitorKeepsItsSettingWhenDisplayNumbersChange() throws {
        let id = try #require(UUID(uuidString: "A1000000-0000-0000-0000-000000000001"))
        let bar = try JSONDecoder().decode(BarSettings.self, from: Data(#"""
        {"revealOnHover":{"displays":["A1000000-0000-0000-0000-000000000001"]}}
        """#.utf8))
        let main = BarDisplay(id: 1, isBuiltIn: false, isMain: true, notch: nil)
        let secondary = BarDisplay(id: 2, isBuiltIn: false, isMain: false, notch: nil)
        #expect(bar.revealOnHover.includes(main, uuid: id, activeID: 1))
        #expect(bar.revealOnHover.includes(secondary, uuid: id, activeID: 1))
        #expect(!bar.revealOnHover.includes(main, uuid: UUID(), activeID: 1))
        #expect(!bar.revealOnHover.includes(main, uuid: nil, activeID: 1))
    }

    @Test func hoverRevealDefaultsToOffAndRejectsInvalidSelectors() throws {
        let standard = try JSONDecoder().decode(BarSettings.self, from: Data("{}".utf8))
        #expect(standard.revealOnHover == .groups(.ids([])))
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BarSettings.self, from: Data(#"{"revealOnHover":true}"#.utf8))
        }
    }
}
