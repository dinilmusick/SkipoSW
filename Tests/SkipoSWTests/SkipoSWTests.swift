import XCTest
@testable import SkipoSW

final class SkipoSWTests: XCTestCase {
    func testSkipoComposerValidatesCompleteManifest() {
        let manifest = SkipoManifest(
            appId: "com.dinilmusick.ataxremote",
            appName: "ATAX Remote",
            version: "0.1.0",
            routes: [
                SkipoRoute(id: "auth.login", plane: .auth, title: "Login"),
                SkipoRoute(id: "main.home", plane: .main, title: "Home")
            ]
        )
        guard case .ok = SkipoComposer.compose(manifest) else {
            return XCTFail("Expected valid manifest")
        }
    }

    func testVerifyDriftCatchesMissingPlanesAndDuplicateRoutes() {
        let broken = SkipoManifest(
            appId: "app.test",
            appName: "Test",
            version: "0.1.0",
            planes: [.auth, .main],
            routes: [
                SkipoRoute(id: "dup", plane: .main, title: "One"),
                SkipoRoute(id: "dup", plane: .settings, title: "Two")
            ]
        )
        let report = SkipoComposer.verifyDrift(broken)
        XCTAssertFalse(report.isValid)
        XCTAssertTrue(report.missingPlanes.contains(.workspaces))
        XCTAssertTrue(report.duplicateRouteIds.contains("dup"))
        XCTAssertTrue(report.unmountedRoutePlanes.contains(.settings))
    }
}
