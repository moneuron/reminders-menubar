import Foundation
import Observation

public enum PreferencesStorageKey {
    public static let menuBarDisplayMode = "menuBarDisplayMode"
    public static let calendarIdentifiersFilter = "calendarIdentifiersFilter"
    public static let calendarIdentifierForSaving = "calendarIdentifierForSaving"
    public static let tagsFilter = "tagsFilter"
    public static let groupingMode = "groupingMode"
    public static let showCompletedReminders = "showCompletedReminders"

    // Legacy keys read once during migration when `menuBarDisplayMode` is absent.
    static let legacyMenuBarCounterType = "menuBarCounterType"
    static let legacyMenuBarReminderPreviewEnabled = "menuBarReminderPreviewEnabled"
}

@MainActor
@Observable
public final class UserPreferencesStore: PreferencesStoreProtocol {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored public var onChange: (() -> Void)?

    public var menuBarDisplayMode: MenuBarDisplayMode {
        didSet {
            guard oldValue != menuBarDisplayMode else { return }
            defaults.set(menuBarDisplayMode.rawValue, forKey: PreferencesStorageKey.menuBarDisplayMode)
            onChange?()
        }
    }

    public var calendarIdentifiersFilter: [String]? {
        didSet {
            guard oldValue != calendarIdentifiersFilter else { return }
            if let value = calendarIdentifiersFilter {
                defaults.set(value, forKey: PreferencesStorageKey.calendarIdentifiersFilter)
            } else {
                defaults.removeObject(forKey: PreferencesStorageKey.calendarIdentifiersFilter)
            }
            onChange?()
        }
    }

    public var calendarIdentifierForSaving: String? {
        didSet {
            guard oldValue != calendarIdentifierForSaving else { return }
            if let value = calendarIdentifierForSaving {
                defaults.set(value, forKey: PreferencesStorageKey.calendarIdentifierForSaving)
            } else {
                defaults.removeObject(forKey: PreferencesStorageKey.calendarIdentifierForSaving)
            }
            onChange?()
        }
    }

    public var tagsFilter: [String] {
        didSet {
            guard oldValue != tagsFilter else { return }
            defaults.set(tagsFilter, forKey: PreferencesStorageKey.tagsFilter)
            onChange?()
        }
    }

    public var groupingMode: GroupingMode {
        didSet {
            guard oldValue != groupingMode else { return }
            defaults.set(groupingMode.rawValue, forKey: PreferencesStorageKey.groupingMode)
            onChange?()
        }
    }

    public var showCompletedReminders: Bool {
        didSet {
            guard oldValue != showCompletedReminders else { return }
            defaults.set(showCompletedReminders, forKey: PreferencesStorageKey.showCompletedReminders)
            onChange?()
        }
    }

    public var reduceTransparency: Bool {
        didSet {
            guard oldValue != reduceTransparency else { return }
            onChange?()
        }
    }

    public var isTransparencyEnabled: Bool {
        !reduceTransparency
    }

    public init(defaults: UserDefaults = .standard, reduceTransparency: Bool = false) {
        self.defaults = defaults
        self.reduceTransparency = reduceTransparency

        self.menuBarDisplayMode = Self.loadOrMigrateDisplayMode(from: defaults)
        self.calendarIdentifiersFilter = defaults.stringArray(
            forKey: PreferencesStorageKey.calendarIdentifiersFilter
        )
        self.calendarIdentifierForSaving = defaults.string(
            forKey: PreferencesStorageKey.calendarIdentifierForSaving
        )
        self.tagsFilter = defaults.stringArray(forKey: PreferencesStorageKey.tagsFilter) ?? []

        if let modeString = defaults.string(forKey: PreferencesStorageKey.groupingMode),
           let mode = GroupingMode(rawValue: modeString) {
            self.groupingMode = mode
        } else {
            self.groupingMode = .schedule
        }
        self.showCompletedReminders = defaults.bool(forKey: PreferencesStorageKey.showCompletedReminders)
    }

    private static func loadOrMigrateDisplayMode(from defaults: UserDefaults) -> MenuBarDisplayMode {
        if let saved = defaults.string(forKey: PreferencesStorageKey.menuBarDisplayMode),
           let mode = MenuBarDisplayMode(rawValue: saved) {
            return mode
        }

        if defaults.bool(forKey: PreferencesStorageKey.legacyMenuBarReminderPreviewEnabled) {
            return .nextReminder
        }

        if let data = defaults.data(forKey: PreferencesStorageKey.legacyMenuBarCounterType),
           let rawCounter = try? JSONDecoder().decode(String.self, from: data),
           rawCounter == "disabled" {
            return .iconOnly
        }

        return .iconAndCount
    }
}
