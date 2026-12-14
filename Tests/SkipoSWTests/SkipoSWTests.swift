import XCTest
import GutSW
import KrnlSW
import FrnlSW
import KloksSW
import FloksSW
@testable import SkipoSW

final class SkipoSWTests: XCTestCase {
    func testSkipoComposerValidatesCompleteManifest() {
        let manifest = SkipoManifest(
            appId: "com.dinilmusick.ataxremote",
            appName: "ATAX Remote",
            version: "0.2.0",
            capabilities: [
                CapabilityRequirement(key: "telemetry.standard", required: true),
                CapabilityRequirement(key: "auth.session", required: true)
            ],
            routes: [
                SkipoRoute(id: "auth.login", plane: .auth, title: "Login"),
                SkipoRoute(id: "main.home", plane: .main, title: "Home")
            ]
        )
        guard case .ok = SkipoComposer.compose(manifest) else {
            return XCTFail("Expected valid manifest")
        }
    }

    func testVerifyDriftCatchesMissingPlanesInvalidSemverAndDuplicateKeys() {
        let broken = SkipoManifest(
            appId: "app.test",
            appName: "Test",
            version: "not-a-semver",
            planes: [.auth, .main],
            capabilities: [
                CapabilityRequirement(key: "cap.a"),
                CapabilityRequirement(key: "cap.a")
            ],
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
        XCTAssertTrue(report.duplicateCapabilityKeys.contains("cap.a"))
        XCTAssertTrue(report.errors.contains { $0.contains("semver") })
    }

    func testSkipoRuntimeBootstrapsFullStack() {
        let telemetry = TelemetryController(initialLevel: .standard)
        let store = InMemoryKeyValueStore()
        let authManager = AuthSessionManager(store: store, telemetry: telemetry)
        let runtime = SkipoRuntime(authManager: authManager, telemetry: telemetry)

        let manifest = SkipoManifest(
            appId: "com.dinilmusick.skipo.demo",
            appName: "Skipo Demo",
            version: "1.0.0",
            routes: [
                SkipoRoute(id: "auth.login", plane: .auth, title: "Login"),
                SkipoRoute(id: "main.home", plane: .main, title: "Home")
            ]
        )
        let updateManifest = AppUpdateManifest(
            latestVersion: "1.2.0",
            minSupportedVersion: "1.0.0",
            downloadUrl: "https://example.com/skipo-demo.ipa"
        )

        switch runtime.bootstrap(manifest: manifest, nowEpochMs: 1000, updateManifest: updateManifest) {
        case .err(let err):
            XCTFail("Unexpected error: \(err)")
        case .ok(let unauthCtx):
            XCTAssertEqual(unauthCtx.activePlane, .auth)
            XCTAssertFalse(unauthCtx.surface.authGate.isAuthenticated)
            XCTAssertEqual(unauthCtx.updateResult, .optionalUpdate(updateManifest))
            if case .ready(let banner) = unauthCtx.surface.updateBannerState {
                XCTAssertEqual(banner.latestVersion, "1.2.0")
                XCTAssertFalse(banner.mandatory)
            } else {
                XCTFail("Expected ready update banner")
            }
        }

        authManager.saveSession(AuthSession(token: "tok-1", accountId: "acct-42", expiresAtEpochMs: 5000))
        switch runtime.bootstrap(manifest: manifest, nowEpochMs: 2000, updateManifest: updateManifest, tokens: .defaultLight) {
        case .err(let err):
            XCTFail("Unexpected error: \(err)")
        case .ok(let authCtx):
            XCTAssertEqual(authCtx.activePlane, .main)
            XCTAssertTrue(authCtx.surface.authGate.isAuthenticated)
            XCTAssertEqual(authCtx.surface.authGate.accountLabel, "acct-42")
            XCTAssertEqual(authCtx.surface.scope.tokens, .defaultLight)
        }
    }
}
