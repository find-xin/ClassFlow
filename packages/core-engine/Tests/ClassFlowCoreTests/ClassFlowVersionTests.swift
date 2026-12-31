import Testing
import ClassFlowCore

@Suite("ClassFlowVersionTests")
struct ClassFlowVersionTests {
    @Test("Verify version string")
    func testVersion() {
        #expect(ClassFlowVersion.version == "2.0.1")
    }
}
