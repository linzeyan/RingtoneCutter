import XCTest

/// Every control of the editor, on a song, a 3-hour recording, a 4K video and a file on
/// another volume. Opt-in, driven by docs/scripts/stress-ui.sh, which injects a
/// main-thread monitor and cuts its log by the marks written here. Asserts only that each
/// step was reached.
@MainActor
final class StressUITests: XCTestCase {
    private var app: XCUIApplication!
    private var marks: FileHandle?
    private let environment = ProcessInfo.processInfo.environment

    override func setUp() async throws {
        try XCTSkipUnless(environment["STRESS_OUT"] != nil, "Opt-in: run docs/scripts/stress-ui.sh.")
        continueAfterFailure = false
        let path = (environment["STRESS_OUT"] ?? "") + "/marks.tsv"
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        marks = FileHandle(forWritingAtPath: path)
        try marks?.seekToEnd()
    }

    func test1Song() {
        open("song.m4a")
        phase("song-idle", settle: 30) {}
        edit("song")
        for round in 1...2 {
            phase("song-play-\(round)") {
                app.buttons["play"].tap()
                sleep(20)
                app.buttons["play"].tap()
            }
        }
        make("song")
        phase("song-idle-after", settle: 20) {}
    }

    func test2LongRecording() {
        open("long.mp3")
        edit("long-mp3-reading")
        phase("long-mp3-rest", settle: 30) {}
        edit("long-mp3")
        make("long-mp3")
    }

    func test3Video() {
        open("video.mov")
        phase("video-reading", settle: 15) {}
        edit("video")
        make("video")
    }

    func test4OtherVolume() {
        open("volume/long.wav")
        phase("volume-reading", settle: 20) {}
        make("volume")
    }

    // MARK: - Driving

    private func edit(_ name: String) {
        phase("\(name)-scrub") {
            let overview = app.descendants(matching: .any)["overview"].firstMatch
            for (from, to) in [(0.1, 0.9), (0.9, 0.2), (0.2, 0.7)] {
                overview.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5)).press(
                    forDuration: 0.05,
                    thenDragTo: overview.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5)),
                    withVelocity: 150, thenHoldForDuration: 0)
            }
        }
        phase("\(name)-edges") {
            for label in ["開始", "結束"] {
                let handle = app.descendants(matching: .other)[label].firstMatch
                for dx in [60.0, -60.0] {
                    let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                                withVelocity: 100, thenHoldForDuration: 0)
                }
            }
        }
        phase("\(name)-nudge") {
            for _ in 0..<10 { app.buttons["開始延後 0.1 秒"].tap() }
        }
    }

    private func make(_ name: String) {
        phase("\(name)-make") {
            app.buttons["makeRingtone"].tap()
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 5))
            alert.buttons.element(boundBy: 1).tap()
            XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 60))
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    }

    private func open(_ file: String) {
        app = XCUIApplication()
        app.launchArguments = ["-openFile", (environment["STRESS_FILES"] ?? "") + "/" + file,
                               "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        app.launchEnvironment = [
            "DYLD_INSERT_LIBRARIES": environment["STRESS_DYLIB"] ?? "",
            "STALLMON_OUT": (environment["STRESS_OUT"] ?? "") + "/stallmon.tsv",
            "STALLMON_APP": "RingtoneCutter",
        ]
        phase("open-\(file)", settle: 3) {
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)["overview"].waitForExistence(timeout: 60))
        }
    }

    private func phase(_ name: String, settle: UInt32 = 2, _ body: () -> Void) {
        mark(name, "begin")
        body()
        sleep(settle)
        mark(name, "end")
    }

    private func mark(_ name: String, _ edge: String) {
        marks?.write(Data("\(Date().timeIntervalSince1970)\t\(name)\t\(edge)\n".utf8))
    }
}
