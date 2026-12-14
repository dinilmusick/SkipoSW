import Foundation
import GutSW
import KrnlSW
import FrnlSW
import KloksSW
import FloksSW

public typealias SkipoError = GutError
public typealias SkipoResult<T: Sendable> = GutResult<T>

public enum SkipoPlane: String, Equatable, Hashable, Sendable, CaseIterable {
    case auth
    case workspaces
    case main
    case settings
}

public struct CapabilityRequirement: Equatable, Sendable {
    public let key: String
    public let required: Bool
    public let description: String

    public init(key: String, required: Bool = true, description: String = "") {
        self.key = key
        self.required = required
        self.description = description
    }
}

public struct SkipoRoute: Equatable, Sendable {
    public let id: String
    public let plane: SkipoPlane
    public let title: String

    public init(id: String, plane: SkipoPlane, title: String) {
        self.id = id
        self.plane = plane
        self.title = title
    }
}

public struct SkipoManifest: Equatable, Sendable {
    public let appId: String
    public let appName: String
    public let version: String
    public let planes: Set<SkipoPlane>
    public let capabilities: [CapabilityRequirement]
    public let routes: [SkipoRoute]

    public init(
        appId: String,
        appName: String,
        version: String,
        planes: Set<SkipoPlane> = Set(SkipoPlane.allCases),
        capabilities: [CapabilityRequirement] = [],
        routes: [SkipoRoute] = []
    ) {
        self.appId = appId
        self.appName = appName
        self.version = version
        self.planes = planes
        self.capabilities = capabilities
        self.routes = routes
    }
}

public struct DriftReport: Equatable, Sendable {
    public let isValid: Bool
    public let missingPlanes: Set<SkipoPlane>
    public let duplicateRouteIds: Set<String>
    public let unmountedRoutePlanes: Set<SkipoPlane>
    public let duplicateCapabilityKeys: Set<String>
    public let errors: [String]
}

public enum SkipoComposer {
    public static func compose(_ manifest: SkipoManifest) -> SkipoResult<SkipoManifest> {
        let drift = verifyDrift(manifest)
        guard drift.isValid else {
            return .err(SkipoError(code: "MANIFEST_DRIFT", message: drift.errors.joined(separator: "; ")))
        }
        return .ok(manifest)
    }

    public static func verifyDrift(_ manifest: SkipoManifest) -> DriftReport {
        var errors: [String] = []
        if GutStrings.isBlankOrEmpty(manifest.appId) {
            errors.append("appId must not be blank")
        }
        if GutStrings.isBlankOrEmpty(manifest.appName) {
            errors.append("appName must not be blank")
        }
        if GutStrings.isBlankOrEmpty(manifest.version) {
            errors.append("version must not be blank")
        } else if case .err(let err) = Semver.parse(manifest.version) {
            errors.append("version is invalid semver: \(err.message)")
        }

        let requiredPlanes = Set(SkipoPlane.allCases)
        let missingPlanes = requiredPlanes.subtracting(manifest.planes)
        if !missingPlanes.isEmpty {
            errors.append("Missing required planes: \(missingPlanes.map(\.rawValue).sorted().joined(separator: ","))")
        }

        var seenCapabilityKeys = Set<String>()
        var duplicateCapabilityKeys = Set<String>()
        for cap in manifest.capabilities {
            if GutStrings.isBlankOrEmpty(cap.key) {
                errors.append("Capability key must not be blank")
            } else if !seenCapabilityKeys.insert(cap.key).inserted {
                duplicateCapabilityKeys.insert(cap.key)
            }
        }
        if !duplicateCapabilityKeys.isEmpty {
            errors.append("Duplicate capability keys: \(duplicateCapabilityKeys.sorted().joined(separator: ","))")
        }

        var seenRouteIds = Set<String>()
        var duplicateRouteIds = Set<String>()
        var unmountedRoutePlanes = Set<SkipoPlane>()
        for route in manifest.routes {
            if GutStrings.isBlankOrEmpty(route.id) {
                errors.append("Route id must not be blank")
            } else if !seenRouteIds.insert(route.id).inserted {
                duplicateRouteIds.insert(route.id)
            }
            if GutStrings.isBlankOrEmpty(route.title) {
                errors.append("Route title must not be blank for id '\(route.id)'")
            }
            if !manifest.planes.contains(route.plane) {
                unmountedRoutePlanes.insert(route.plane)
            }
        }
        if !duplicateRouteIds.isEmpty {
            errors.append("Duplicate route IDs: \(duplicateRouteIds.sorted().joined(separator: ","))")
        }
        if !unmountedRoutePlanes.isEmpty {
            errors.append("Routes reference unmounted planes: \(unmountedRoutePlanes.map(\.rawValue).sorted().joined(separator: ","))")
        }

        return DriftReport(
            isValid: errors.isEmpty,
            missingPlanes: missingPlanes,
            duplicateRouteIds: duplicateRouteIds,
            unmountedRoutePlanes: unmountedRoutePlanes,
            duplicateCapabilityKeys: duplicateCapabilityKeys,
            errors: errors
        )
    }
}

public struct SkipoShellContext: Sendable {
    public let manifest: SkipoManifest
    public let activePlane: SkipoPlane
    public let surface: FloksSurfaceModel
    public let updateResult: UpdateCheckResult

    public init(
        manifest: SkipoManifest,
        activePlane: SkipoPlane,
        surface: FloksSurfaceModel,
        updateResult: UpdateCheckResult
    ) {
        self.manifest = manifest
        self.activePlane = activePlane
        self.surface = surface
        self.updateResult = updateResult
    }
}

public final class SkipoRuntime {
    private let telemetry: TelemetryController?
    private let authManager: AuthSessionManager
    private let uiCoordinator: FloksUiCoordinator

    public init(
        authManager: AuthSessionManager,
        telemetry: TelemetryController? = nil
    ) {
        self.authManager = authManager
        self.telemetry = telemetry
        self.uiCoordinator = FloksUiCoordinator(telemetry: telemetry)
    }

    public func bootstrap(
        manifest: SkipoManifest,
        nowEpochMs: Int64,
        updateManifest: AppUpdateManifest? = nil,
        tokens: FrnlThemeTokens = .defaultDark
    ) -> SkipoResult<SkipoShellContext> {
        switch SkipoComposer.compose(manifest) {
        case .err(let err):
            return .err(err)
        case .ok(let validManifest):
            let session = authManager.currentSession(nowEpochMs: nowEpochMs)
            let isAuthenticated = session != nil
            let activePlane: SkipoPlane = isAuthenticated ? .main : .auth

            let updateResult: UpdateCheckResult
            let bannerState: ComponentState<AppUpdateBannerModel>
            if let updateManifest {
                updateResult = UpdateChecker.check(
                    currentVersion: validManifest.version,
                    manifest: updateManifest,
                    telemetry: telemetry
                )
                switch updateResult {
                case .optionalUpdate(let m):
                    switch AppUpdateBannerModel.fromRelease(
                        currentVersion: validManifest.version,
                        latestVersion: m.latestVersion,
                        downloadUrl: m.downloadUrl,
                        mandatory: false
                    ) {
                    case .ok(let banner): bannerState = .ready(banner)
                    case .err(let err): bannerState = .failed(code: err.code, message: err.message)
                    }
                case .mandatoryUpdate(let m):
                    switch AppUpdateBannerModel.fromRelease(
                        currentVersion: validManifest.version,
                        latestVersion: m.latestVersion,
                        downloadUrl: m.downloadUrl,
                        mandatory: true
                    ) {
                    case .ok(let banner): bannerState = .ready(banner)
                    case .err(let err): bannerState = .failed(code: err.code, message: err.message)
                    }
                case .upToDate:
                    bannerState = .idle
                case .invalidManifest(let reason):
                    bannerState = .failed(code: "INVALID_UPDATE_MANIFEST", message: reason)
                }
            } else {
                updateResult = .upToDate
                bannerState = .idle
            }

            let badge = FloksStatusBadgeModel(
                label: isAuthenticated ? "Connected" : "Sign In Required",
                tone: isAuthenticated ? .success : .warning
            )
            let gate = LuthAuthGateModel(
                title: validManifest.appName,
                subtitle: isAuthenticated ? "Workspace Ready" : "Authenticate to continue",
                isAuthenticated: isAuthenticated,
                accountLabel: session?.accountId
            )

            switch uiCoordinator.buildSurface(
                scopeId: validManifest.appId,
                tokens: tokens,
                statusBadge: badge,
                authGate: gate,
                updateBannerState: bannerState
            ) {
            case .err(let err):
                return .err(err)
            case .ok(let surface):
                telemetry?.record(
                    event: "skipo.runtime.bootstrapped",
                    requiredLevel: .standard,
                    attributes: [
                        "appId": validManifest.appId,
                        "activePlane": activePlane.rawValue
                    ]
                )
                return .ok(SkipoShellContext(
                    manifest: validManifest,
                    activePlane: activePlane,
                    surface: surface,
                    updateResult: updateResult
                ))
            }
        }
    }
}
