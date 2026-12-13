import Foundation

public struct SkipoError: Error, Equatable, Sendable {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }
}

public enum SkipoResult<T: Sendable>: Sendable {
    case ok(T)
    case err(SkipoError)
}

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
        if manifest.appId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("appId must not be blank")
        }
        if manifest.appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("appName must not be blank")
        }
        if manifest.version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append("version must not be blank")
        }

        let requiredPlanes = Set(SkipoPlane.allCases)
        let missingPlanes = requiredPlanes.subtracting(manifest.planes)
        if !missingPlanes.isEmpty {
            errors.append("Missing required planes: \(missingPlanes.map(\.rawValue).sorted().joined(separator: ","))")
        }

        var seenRouteIds = Set<String>()
        var duplicateRouteIds = Set<String>()
        var unmountedRoutePlanes = Set<SkipoPlane>()
        for route in manifest.routes {
            if !seenRouteIds.insert(route.id).inserted {
                duplicateRouteIds.insert(route.id)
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
            errors: errors
        )
    }
}
