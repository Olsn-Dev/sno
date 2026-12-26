import Foundation
import Testing
@testable import Sno

@Suite struct UpdatesTests {
    @Test func versionsAreComparedAsNumbers() {
        #expect(Updates.isNewer("v0.10.0", than: "0.9.1"))
        #expect(!Updates.isNewer("v0.1", than: "0.1.0"))
        #expect(!Updates.isNewer("0.0.9", than: "0.1.0"))
    }

    @Test func onlyPlainVersionsAndFileNamesAreAccepted() {
        func release(_ tag: String, _ asset: String) -> Release? {
            Updates.release(from: Data(#"{"tag_name":"\#(tag)","body":"Nytt","assets":[{"name":"\#(asset)"}]}"#.utf8))
        }
        #expect(release("v0.2.0", "Sno-0.2.0.zip")?.asset == "Sno-0.2.0.zip")
        #expect(release("--repo=x", "a.zip") == nil)
        #expect(release("v1/../..", "a.zip") == nil)
        #expect(release("v0.2.0", "-x.zip")?.asset == nil)
        #expect(release("v0.2.0", "*.zip")?.asset == nil)
        #expect(release("v0.2.0", "../a.zip")?.asset == nil)
    }
}
