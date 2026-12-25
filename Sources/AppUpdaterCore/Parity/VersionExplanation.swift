import Foundation

/// Human-readable explanation of a version comparison (Updatest Version
/// Comparison section).
public struct VersionComparisonExplanation: Hashable, Sendable {
    public enum Verdict: String, Hashable, Sendable {
        case updateAvailable
        case equivalent
        case installedHigher
        case indeterminate
    }

    public var verdict: Verdict
    public var summary: String
    public var detail: String
    public var firstDifferenceIndex: Int?
    public var installedComponent: String?
    public var latestComponent: String?

    public init(
        verdict: Verdict,
        summary: String,
        detail: String,
        firstDifferenceIndex: Int? = nil,
        installedComponent: String? = nil,
        latestComponent: String? = nil
    ) {
        self.verdict = verdict
        self.summary = summary
        self.detail = detail
        self.firstDifferenceIndex = firstDifferenceIndex
        self.installedComponent = installedComponent
        self.latestComponent = latestComponent
    }
}

public enum VersionExplanationService {
    public static func explain(installed: String?, latest: String?) -> VersionComparisonExplanation {
        guard let installed, !installed.isEmpty, let latest, !latest.isEmpty else {
            return VersionComparisonExplanation(
                verdict: .indeterminate,
                summary: "Version comparison is indeterminate",
                detail: "One of the versions is missing, so AppUpdater cannot rank them reliably.")
        }
        let installedVersion = AppVersion(installed)
        let latestVersion = AppVersion(latest)
        guard installedVersion.isParseable, latestVersion.isParseable else {
            return VersionComparisonExplanation(
                verdict: .indeterminate,
                summary: "Version comparison is indeterminate",
                detail: "The version formats cannot be compared reliably: installed " + installed + ", latest " + latest + ".")
        }
        let order = latestVersion.compare(to: installedVersion)
        let installedComponents = installedVersion.components ?? []
        let latestComponents = latestVersion.components ?? []
        let count = max(installedComponents.count, latestComponents.count)
        var firstIndex: Int?
        for index in 0..<count {
            let left = index < installedComponents.count ? installedComponents[index] : AppVersion.Component.zero
            let right = index < latestComponents.count ? latestComponents[index] : AppVersion.Component.zero
            if left != right {
                firstIndex = index
                break
            }
        }
        let installedComponent = firstIndex.flatMap { $0 < installedComponents.count ? describe(installedComponents[$0]) : "0" }
        let latestComponent = firstIndex.flatMap { $0 < latestComponents.count ? describe(latestComponents[$0]) : "0" }
        let differenceDetail: String
        if let firstIndex {
            differenceDetail = "They first differ at component " + String(firstIndex + 1)
                + ": installed " + (installedComponent ?? "?") + " vs latest " + (latestComponent ?? "?") + "."
        } else {
            differenceDetail = "Every component is equivalent after zero-filling."
        }
        switch order {
        case .greater:
            return VersionComparisonExplanation(
                verdict: .updateAvailable,
                summary: "An update is available because the latest ranks higher than the installed version.",
                detail: differenceDetail,
                firstDifferenceIndex: firstIndex,
                installedComponent: installedComponent,
                latestComponent: latestComponent)
        case .equal:
            return VersionComparisonExplanation(
                verdict: .equivalent,
                summary: "No update is shown because the versions are equivalent.",
                detail: differenceDetail,
                firstDifferenceIndex: firstIndex,
                installedComponent: installedComponent,
                latestComponent: latestComponent)
        case .less:
            return VersionComparisonExplanation(
                verdict: .installedHigher,
                summary: "No update is shown because the installed version ranks higher than the latest.",
                detail: differenceDetail,
                firstDifferenceIndex: firstIndex,
                installedComponent: installedComponent,
                latestComponent: latestComponent)
        }
    }

    private static func describe(_ component: AppVersion.Component) -> String {
        var text = component.number
        switch component.qualifier {
        case .prerelease: text += " (prerelease)"
        case .alpha: text += " (alpha)"
        case .beta: text += " (beta)"
        case .rc: text += " (rc)"
        case .plain: break
        }
        if component.sequence != "0" && !component.sequence.isEmpty {
            text += "." + component.sequence
        }
        return text
    }
}
