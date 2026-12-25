// CodeSignature.swift — read-only code-signature facts for an app bundle.
//
// Used by the scanner (capture installed identity) and by the deploy/swap
// path (verify the staged update matches the installed app before any rename).
// Security.framework only; no process spawning, no network, no writes.

import Foundation
import Security

/// Facts read from a bundle's code signature. `nil` team ID means the bundle
/// is ad-hoc signed or unsigned; `isValid` is the result of
/// `SecStaticCodeCheckValidity` (tampered signatures fail).
public struct CodeSignatureInfo: Codable, Hashable, Sendable {
    public var teamID: String?
    public var identifier: String?
    public var designatedRequirement: String?
    public var isValid: Bool
    public var isAdHoc: Bool
    public var isUnsigned: Bool
    public var error: String?

    public init(
        teamID: String? = nil,
        identifier: String? = nil,
        designatedRequirement: String? = nil,
        isValid: Bool = false,
        isAdHoc: Bool = false,
        isUnsigned: Bool = true,
        error: String? = nil
    ) {
        self.teamID = teamID
        self.identifier = identifier
        self.designatedRequirement = designatedRequirement
        self.isValid = isValid
        self.isAdHoc = isAdHoc
        self.isUnsigned = isUnsigned
        self.error = error
    }
}

/// Injectable probe seam (tests use a stub; production uses `.live`).
public struct CodeSignatureProbe: Sendable {
    public typealias Read = @Sendable (URL) -> CodeSignatureInfo
    private let read: Read

    public init(read: @escaping Read) {
        self.read = read
    }

    public func probe(appBundleURL: URL) -> CodeSignatureInfo {
        read(appBundleURL)
    }

    public static let live = CodeSignatureProbe { url in
        CodeSignatureProbe.readLive(appBundleURL: url)
    }

    /// Metadata-only probe for inventory scans: reads team ID, identifier and
    /// designated requirement without hashing the whole bundle via
    /// SecStaticCodeCheckValidity. The swap path still uses `.live` (full
    /// validity check) for both installed and staged bundles.
    public static let metadata = CodeSignatureProbe { url in
        CodeSignatureProbe.readLive(appBundleURL: url, checkValidity: false)
    }

    /// Production implementation using Security.framework.
    public static func readLive(
        appBundleURL: URL, checkValidity: Bool = true
    ) -> CodeSignatureInfo {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(
            appBundleURL as CFURL, SecCSFlags(rawValue: 0), &staticCode)
        guard createStatus == errSecSuccess, let code = staticCode else {
            return CodeSignatureInfo(
                isValid: false, isAdHoc: false, isUnsigned: true,
                error: "SecStaticCodeCreateWithPath failed: \(Self.message(createStatus))")
        }

        var infoCF: CFDictionary?
        let infoStatus = SecCodeCopySigningInformation(
            code, SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)), &infoCF)
        let info = (infoCF as? [String: Any]) ?? [:]
        let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String
        let identifier = info[kSecCodeInfoIdentifier as String] as? String
        let flags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        // kSecCodeSignatureAdhoc = 0x0002 (Security.framework constant not
        // exposed to Swift on this SDK).
        let isAdHoc = (flags & 0x0002) != 0

        var requirementString: String?
        var requirement: SecRequirement?
        if SecCodeCopyDesignatedRequirement(code, SecCSFlags(rawValue: 0), &requirement) == errSecSuccess,
           let requirement {
            var text: CFString?
            if SecRequirementCopyString(requirement, SecCSFlags(rawValue: 0), &text) == errSecSuccess,
               let text {
                requirementString = text as String
            }
        }

        let isValid: Bool
        let validityError: String?
        if checkValidity {
            let validityStatus = SecStaticCodeCheckValidity(
                code, SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures)), nil)
            isValid = validityStatus == errSecSuccess
            validityError = isValid
                ? nil
                : "SecStaticCodeCheckValidity failed: \(Self.message(validityStatus))"
        } else {
            isValid = false
            validityError = "validity check skipped (metadata-only probe)"
        }
        let isUnsigned = infoStatus != errSecSuccess || identifier == nil
        var error: String?
        if infoStatus != errSecSuccess {
            error = "SecCodeCopySigningInformation failed: \(Self.message(infoStatus))"
        } else if let validityError {
            error = validityError
        }

        return CodeSignatureInfo(
            teamID: teamID,
            identifier: identifier,
            designatedRequirement: requirementString,
            isValid: isValid,
            isAdHoc: isAdHoc,
            isUnsigned: isUnsigned,
            error: error
        )
    }

    private static func message(_ status: OSStatus) -> String {
        if let cf = SecCopyErrorMessageString(status, nil) {
            return "\(cf as String) (\(status))"
        }
        return "OSStatus \(status)"
    }
}

/// Verifies that a staged update bundle's signature identity matches the
/// installed app it is about to replace. Pure decision over two probes.
public enum CodeSignatureVerifier {
    public enum Verdict: Equatable, Sendable {
        case match(detail: String)
        case mismatch(reason: String)
    }

    public static func verify(
        installed: CodeSignatureInfo,
        staged: CodeSignatureInfo
    ) -> Verdict {
        // Unsigned-to-unsigned is the only case with no cryptographic identity
        // to compare; it is allowed and recorded honestly.
        if installed.isUnsigned && staged.isUnsigned {
            return .match(detail: "installed and staged apps are both unsigned (no cryptographic identity to match)")
        }
        if staged.isUnsigned {
            return .mismatch(
                reason: "staged app is unsigned; installed app has a signature identity")
        }
        if installed.isUnsigned {
            return .mismatch(
                reason: "installed app is unsigned but staged app is signed")
        }
        // A tampered staged bundle is always refused, even if its team ID
        // matches: the signature must validate over the bytes on disk.
        if !staged.isValid {
            return .mismatch(
                reason: "staged app code signature is invalid or tampered: "
                    + (staged.error ?? "SecStaticCodeCheckValidity failed"))
        }
        if let installedTeam = installed.teamID, !installedTeam.isEmpty {
            guard let stagedTeam = staged.teamID, !stagedTeam.isEmpty else {
                return .mismatch(
                    reason: "staged app is not signed with a team ID; installed app team ID is \(installedTeam)")
            }
            guard stagedTeam == installedTeam else {
                return .mismatch(
                    reason: "code signature team ID mismatch: installed \(installedTeam), staged \(stagedTeam)")
            }
            if let installedReq = installed.designatedRequirement,
               let stagedReq = staged.designatedRequirement,
               !installedReq.isEmpty, !stagedReq.isEmpty,
               installedReq != stagedReq {
                return .mismatch(
                    reason: "designated requirement mismatch: installed '\(installedReq)', staged '\(stagedReq)'")
            }
            return .match(detail: "team ID \(installedTeam) matches; staged signature valid")
        }

        // Installed app has no team ID (ad-hoc). A staged app signed with a
        // team ID is an identity change and is refused.
        if let stagedTeam = staged.teamID, !stagedTeam.isEmpty {
            return .mismatch(
                reason: "installed app has no team ID (ad-hoc) but staged app is signed by team \(stagedTeam)")
        }
        if installed.isAdHoc {
            guard staged.isAdHoc else {
                return .mismatch(
                    reason: "installed app is ad-hoc signed but staged app is not ad-hoc signed")
            }
            return .match(detail: "ad-hoc signature valid on both installed and staged bundles")
        }
        return .match(detail: "installed app has no team ID; staged app has no team ID")
    }
}
