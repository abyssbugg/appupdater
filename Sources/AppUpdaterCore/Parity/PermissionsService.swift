import Foundation

/// One TCC permission declared by an app's Info.plist usage strings.
public struct AppPermission: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var detail: String
    public var symbol: String
    public var plistKey: String

    public init(id: String, title: String, detail: String, symbol: String, plistKey: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.plistKey = plistKey
    }
}

/// Reads the usage-description keys an app declares. Read-only; never prompts
/// for or grants a permission.
public struct KnownPermissionKey: Hashable, Sendable {
    public let key: String
    public let id: String
    public let title: String
    public let symbol: String

    public init(key: String, id: String, title: String, symbol: String) {
        self.key = key
        self.id = id
        self.title = title
        self.symbol = symbol
    }
}

public struct KnownEntitlementKey: Hashable, Sendable {
    public let key: String
    public let id: String
    public let title: String
    public let symbol: String
    public let detail: String

    public init(key: String, id: String, title: String, symbol: String, detail: String) {
        self.key = key
        self.id = id
        self.title = title
        self.symbol = symbol
        self.detail = detail
    }
}

public enum PermissionsService {
    public static let knownKeys: [KnownPermissionKey] = [
        KnownPermissionKey(key: "NSCameraUsageDescription", id: "camera", title: "Camera", symbol: "camera"),
        KnownPermissionKey(key: "NSMicrophoneUsageDescription", id: "microphone", title: "Microphone", symbol: "mic"),
        KnownPermissionKey(key: "NSLocationUsageDescription", id: "location", title: "Location", symbol: "location"),
        KnownPermissionKey(key: "NSLocationWhenInUseUsageDescription", id: "location", title: "Location", symbol: "location"),
        KnownPermissionKey(key: "NSLocationAlwaysUsageDescription", id: "location", title: "Location", symbol: "location"),
        KnownPermissionKey(key: "NSContactsUsageDescription", id: "contacts", title: "Contacts", symbol: "person.2"),
        KnownPermissionKey(key: "NSCalendarsUsageDescription", id: "calendars", title: "Calendars", symbol: "calendar"),
        KnownPermissionKey(key: "NSRemindersUsageDescription", id: "reminders", title: "Reminders", symbol: "checklist"),
        KnownPermissionKey(key: "NSPhotoLibraryUsageDescription", id: "photos", title: "Photos", symbol: "photo.on.rectangle"),
        KnownPermissionKey(key: "NSPhotoLibraryAddUsageDescription", id: "photos", title: "Photos", symbol: "photo.on.rectangle"),
        KnownPermissionKey(key: "NSAppleEventsUsageDescription", id: "appleEvents", title: "Automation", symbol: "applescript"),
        KnownPermissionKey(key: "NSSystemAdministrationUsageDescription", id: "systemAdministration", title: "System Administration", symbol: "lock.shield"),
        KnownPermissionKey(key: "NSBluetoothAlwaysUsageDescription", id: "bluetooth", title: "Bluetooth", symbol: "wave.3.right"),
        KnownPermissionKey(key: "NSHomeKitUsageDescription", id: "homeKit", title: "HomeKit", symbol: "house"),
        KnownPermissionKey(key: "NSHealthShareUsageDescription", id: "health", title: "Health", symbol: "heart"),
        KnownPermissionKey(key: "NSMotionUsageDescription", id: "motion", title: "Motion & Fitness", symbol: "figure.walk"),
        KnownPermissionKey(key: "NSSpeechRecognitionUsageDescription", id: "speechRecognition", title: "Speech Recognition", symbol: "waveform"),
        KnownPermissionKey(key: "NSFaceIDUsageDescription", id: "faceID", title: "Face ID", symbol: "faceid"),
        KnownPermissionKey(key: "NSLocalNetworkUsageDescription", id: "localNetwork", title: "Local Network", symbol: "network"),
        KnownPermissionKey(key: "NSNearbyInteractionUsageDescription", id: "nearbyInteraction", title: "Nearby Interaction", symbol: "dot.radiowaves.left.and.right"),
        KnownPermissionKey(key: "NSFocusStatusUsageDescription", id: "focusStatus", title: "Focus Status", symbol: "moon"),
        KnownPermissionKey(key: "NSAppleMusicUsageDescription", id: "mediaLibrary", title: "Media & Apple Music", symbol: "music.note"),
        KnownPermissionKey(key: "NSDownloadsFolderUsageDescription", id: "downloadsFolder", title: "Downloads Folder", symbol: "arrow.down.circle"),
        KnownPermissionKey(key: "NSDocumentsFolderUsageDescription", id: "documentsFolder", title: "Documents Folder", symbol: "doc"),
        KnownPermissionKey(key: "NSDesktopFolderUsageDescription", id: "desktopFolder", title: "Desktop Folder", symbol: "desktopcomputer"),
        KnownPermissionKey(key: "NSRemovableVolumesUsageDescription", id: "removableVolumes", title: "Removable Volumes", symbol: "externaldrive"),
        KnownPermissionKey(key: "NSNetworkVolumesUsageDescription", id: "networkVolumes", title: "Network Volumes", symbol: "externaldrive.connected.to.line.below"),
        KnownPermissionKey(key: "NSFileProviderDomainUsageDescription", id: "fileProviderDomain", title: "File Provider", symbol: "folder.badge.gearshape"),
    ]

    public static let knownEntitlementKeys: [KnownEntitlementKey] = [
        KnownEntitlementKey(key: "com.apple.security.automation.apple-events", id: "appleEvents", title: "Automation", symbol: "applescript", detail: "The app can control other apps using Apple events."),
        KnownEntitlementKey(key: "com.apple.security.temporary-exception.apple-events", id: "appleEvents", title: "Automation", symbol: "applescript", detail: "The app can control other apps using Apple events."),
        KnownEntitlementKey(key: "com.apple.security.scripting-targets", id: "appleEvents", title: "Automation", symbol: "applescript", detail: "The app can control other apps using Apple events."),
        KnownEntitlementKey(key: "com.apple.security.device.camera", id: "camera", title: "Camera", symbol: "camera", detail: "The app can use your camera."),
        KnownEntitlementKey(key: "com.apple.security.device.microphone", id: "microphone", title: "Microphone", symbol: "mic", detail: "The app can use your microphone."),
        KnownEntitlementKey(key: "com.apple.security.device.audio-input", id: "microphone", title: "Microphone", symbol: "mic", detail: "The app can use your microphone."),
        KnownEntitlementKey(key: "com.apple.security.device.bluetooth", id: "bluetooth", title: "Bluetooth", symbol: "wave.3.right", detail: "The app can use Bluetooth."),
        KnownEntitlementKey(key: "com.apple.security.personal-information.location", id: "location", title: "Location", symbol: "location", detail: "The app can use your location."),
        KnownEntitlementKey(key: "com.apple.security.personal-information.contacts", id: "contacts", title: "Contacts", symbol: "person.2", detail: "The app can access your contacts."),
        KnownEntitlementKey(key: "com.apple.security.personal-information.addressbook", id: "contacts", title: "Contacts", symbol: "person.2", detail: "The app can access your contacts."),
        KnownEntitlementKey(key: "com.apple.security.personal-information.calendars", id: "calendars", title: "Calendars", symbol: "calendar", detail: "The app can access your calendars."),
        KnownEntitlementKey(key: "com.apple.security.personal-information.photos-library", id: "photos", title: "Photos", symbol: "photo.on.rectangle", detail: "The app can access your photo library."),
        KnownEntitlementKey(key: "com.apple.security.files.downloads.read-only", id: "downloadsFolder", title: "Downloads Folder", symbol: "arrow.down.circle", detail: "The app can access your Downloads folder."),
        KnownEntitlementKey(key: "com.apple.security.files.downloads.read-write", id: "downloadsFolder", title: "Downloads Folder", symbol: "arrow.down.circle", detail: "The app can access your Downloads folder."),
        KnownEntitlementKey(key: "com.apple.security.files.user-selected.read-only", id: "userSelectedFiles", title: "User Selected Files", symbol: "doc", detail: "The app can access files and folders you explicitly choose."),
        KnownEntitlementKey(key: "com.apple.security.files.user-selected.read-write", id: "userSelectedFiles", title: "User Selected Files", symbol: "doc", detail: "The app can access files and folders you explicitly choose."),
        KnownEntitlementKey(key: "com.apple.security.files.desktop.read-only", id: "desktopFolder", title: "Desktop Folder", symbol: "desktopcomputer", detail: "The app can access your Desktop folder."),
        KnownEntitlementKey(key: "com.apple.security.files.desktop.read-write", id: "desktopFolder", title: "Desktop Folder", symbol: "desktopcomputer", detail: "The app can access your Desktop folder."),
        KnownEntitlementKey(key: "com.apple.security.files.documents.read-only", id: "documentsFolder", title: "Documents Folder", symbol: "doc", detail: "The app can access your Documents folder."),
        KnownEntitlementKey(key: "com.apple.security.files.documents.read-write", id: "documentsFolder", title: "Documents Folder", symbol: "doc", detail: "The app can access your Documents folder."),
        KnownEntitlementKey(key: "com.apple.security.print", id: "printing", title: "Printing", symbol: "printer", detail: "The app can print documents."),
    ]

    public static func entitlementPermissions(keys: [String]) -> [AppPermission] {
        let keySet = Set(keys)
        var seen = Set<String>()
        var result: [AppPermission] = []
        for entry in knownEntitlementKeys where keySet.contains(entry.key) {
            guard seen.insert(entry.id).inserted else { continue }
            result.append(AppPermission(
                id: entry.id,
                title: entry.title,
                detail: entry.detail,
                symbol: entry.symbol,
                plistKey: entry.key))
        }
        return result
    }

    public static func permissions(forAppAt path: String) -> [AppPermission] {
        let bundleURL = URL(fileURLWithPath: path, isDirectory: true)
        let plist = InfoProbe.infoDictionary(appBundleURL: bundleURL)
        var seen = Set<String>()
        var result: [AppPermission] = []
        for entry in knownKeys {
            guard let detail = plist[entry.key] as? String, !detail.isEmpty else { continue }
            guard seen.insert(entry.id).inserted else { continue }
            result.append(AppPermission(
                id: entry.id,
                title: entry.title,
                detail: detail,
                symbol: entry.symbol,
                plistKey: entry.key))
        }
        return result
    }
}
