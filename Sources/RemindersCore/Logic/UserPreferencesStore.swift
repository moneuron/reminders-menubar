import Foundation
import Observation

public enum PreferencesStorageKey {
    public static let reminderMenuBarIcon = "reminderMenuBarIcon"
    public static let calendarIdentifiersFilter = "calendarIdentifiersFilter"
    public static let calendarIdentifierForSaving = "calendarIdentifierForSaving"
    public static let autoSuggestTodayForNewReminders = "autoSuggestTodayForNewReminders"
    public static let closePopoverAfterCreatingReminder = "closePopoverAfterCreatingReminder"
    public static let rmbColorScheme = "rmbColorScheme"
    public static let preferTransparentBackground = "backgroundIsTransparent"
    public static let showRemindersWithDueDateOnTop = "showRemindersWithDueDateOnTop"
    public static let sortRemindersByFlagAndPriority = "sortRemindersByPriority"
    public static let reminderSortingOrder = "reminderSortingOrder"
    public static let showExternalLinksInReminderItem = "showExternalLinksInReminderItem"
    public static let showNotesInReminderItem = "showNotesInReminderItem"
    public static let completionAnimationEnabled = "completionAnimationEnabled"
    public static let menuBarCounterType = "menuBarCounterType"
    public static let filterMenuBarContentByCalendar = "filterMenuBarCountByCalendar"
    public static let hideMenuBarIconWhenContentIsShown = "hideMenuBarIconWhenCounterIsShown"
    public static let menuBarReminderPreviewEnabled = "menuBarReminderPreviewEnabled"
    public static let menuBarReminderPreviewTimeAhead = "menuBarReminderPreviewTimeAhead"
    public static let menuBarReminderPreviewMaxLength = "menuBarReminderPreviewMaxLength"
    public static let hideCounterWhenReminderPreviewIsShown = "hideCounterWhenReminderPreviewIsShown"
    public static let menuBarReminderPreviewShowTodayReminders = "menuBarReminderPreviewShowTodayReminders"
    public static let copyProperties = "copyProperties"
    public static let copyIncludePropertyNames = "copyIncludePropertyNames"
    public static let tagsFilter = "tagsFilter"
    public static let groupingMode = "groupingMode"
    public static let showCompletedReminders = "showCompletedReminders"
}

@MainActor
@Observable
public final class UserPreferencesStore: PreferencesStoreProtocol {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored public var onChange: (() -> Void)?

    public var reminderMenuBarIcon: RmbIcon {
        didSet {
            guard oldValue != reminderMenuBarIcon else { return }
            defaults.set(reminderMenuBarIcon.rawValue, forKey: PreferencesStorageKey.reminderMenuBarIcon)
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

    public var autoSuggestToday: Bool {
        didSet {
            guard oldValue != autoSuggestToday else { return }
            defaults.set(autoSuggestToday, forKey: PreferencesStorageKey.autoSuggestTodayForNewReminders)
            onChange?()
        }
    }

    public var closePopoverAfterCreatingReminder: Bool {
        didSet {
            guard oldValue != closePopoverAfterCreatingReminder else { return }
            defaults.set(
                closePopoverAfterCreatingReminder,
                forKey: PreferencesStorageKey.closePopoverAfterCreatingReminder
            )
            onChange?()
        }
    }

    public var rmbColorScheme: RmbColorScheme {
        didSet {
            guard oldValue != rmbColorScheme else { return }
            defaults.set(rmbColorScheme.rawValue, forKey: PreferencesStorageKey.rmbColorScheme)
            onChange?()
        }
    }

    public var preferTransparentBackground: Bool {
        didSet {
            guard oldValue != preferTransparentBackground else { return }
            defaults.set(preferTransparentBackground, forKey: PreferencesStorageKey.preferTransparentBackground)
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
        preferTransparentBackground && !reduceTransparency
    }

    public var showRemindersWithDueDateOnTop: Bool {
        didSet {
            guard oldValue != showRemindersWithDueDateOnTop else { return }
            defaults.set(showRemindersWithDueDateOnTop, forKey: PreferencesStorageKey.showRemindersWithDueDateOnTop)
            onChange?()
        }
    }

    public var sortRemindersByFlagAndPriority: Bool {
        didSet {
            guard oldValue != sortRemindersByFlagAndPriority else { return }
            defaults.set(sortRemindersByFlagAndPriority, forKey: PreferencesStorageKey.sortRemindersByFlagAndPriority)
            onChange?()
        }
    }

    public var reminderSortingOrder: RmbSortingOrder {
        didSet {
            guard oldValue != reminderSortingOrder else { return }
            Self.encodeJSON(reminderSortingOrder, forKey: PreferencesStorageKey.reminderSortingOrder, in: defaults)
            onChange?()
        }
    }

    public var showExternalLinksInReminderItem: Bool {
        didSet {
            guard oldValue != showExternalLinksInReminderItem else { return }
            defaults.set(
                showExternalLinksInReminderItem,
                forKey: PreferencesStorageKey.showExternalLinksInReminderItem
            )
            onChange?()
        }
    }

    public var showNotesInReminderItem: Bool {
        didSet {
            guard oldValue != showNotesInReminderItem else { return }
            defaults.set(showNotesInReminderItem, forKey: PreferencesStorageKey.showNotesInReminderItem)
            onChange?()
        }
    }

    public var completionAnimationEnabled: Bool {
        didSet {
            guard oldValue != completionAnimationEnabled else { return }
            defaults.set(completionAnimationEnabled, forKey: PreferencesStorageKey.completionAnimationEnabled)
            onChange?()
        }
    }

    public var menuBarCounterType: RmbMenuBarCounterType {
        didSet {
            guard oldValue != menuBarCounterType else { return }
            Self.encodeJSON(menuBarCounterType, forKey: PreferencesStorageKey.menuBarCounterType, in: defaults)
            onChange?()
        }
    }

    public var filterMenuBarContentByCalendar: Bool {
        didSet {
            guard oldValue != filterMenuBarContentByCalendar else { return }
            defaults.set(
                filterMenuBarContentByCalendar,
                forKey: PreferencesStorageKey.filterMenuBarContentByCalendar
            )
            onChange?()
        }
    }

    public var hideMenuBarIconWhenContentIsShown: Bool {
        didSet {
            guard oldValue != hideMenuBarIconWhenContentIsShown else { return }
            defaults.set(
                hideMenuBarIconWhenContentIsShown,
                forKey: PreferencesStorageKey.hideMenuBarIconWhenContentIsShown
            )
            onChange?()
        }
    }

    public var menuBarReminderPreviewEnabled: Bool {
        didSet {
            guard oldValue != menuBarReminderPreviewEnabled else { return }
            defaults.set(
                menuBarReminderPreviewEnabled,
                forKey: PreferencesStorageKey.menuBarReminderPreviewEnabled
            )
            onChange?()
        }
    }

    public var menuBarReminderPreviewTimeAhead: RmbMenuBarPreviewTimeAhead {
        didSet {
            guard oldValue != menuBarReminderPreviewTimeAhead else { return }
            Self.encodeJSON(
                menuBarReminderPreviewTimeAhead,
                forKey: PreferencesStorageKey.menuBarReminderPreviewTimeAhead,
                in: defaults
            )
            onChange?()
        }
    }

    public var menuBarReminderPreviewMaxLength: Int {
        didSet {
            guard oldValue != menuBarReminderPreviewMaxLength else { return }
            defaults.set(
                menuBarReminderPreviewMaxLength,
                forKey: PreferencesStorageKey.menuBarReminderPreviewMaxLength
            )
            onChange?()
        }
    }

    public var hideCounterWhenReminderPreviewIsShown: Bool {
        didSet {
            guard oldValue != hideCounterWhenReminderPreviewIsShown else { return }
            defaults.set(
                hideCounterWhenReminderPreviewIsShown,
                forKey: PreferencesStorageKey.hideCounterWhenReminderPreviewIsShown
            )
            onChange?()
        }
    }

    public var menuBarReminderPreviewShowTodayReminders: Bool {
        didSet {
            guard oldValue != menuBarReminderPreviewShowTodayReminders else { return }
            defaults.set(
                menuBarReminderPreviewShowTodayReminders,
                forKey: PreferencesStorageKey.menuBarReminderPreviewShowTodayReminders
            )
            onChange?()
        }
    }

    public var copyPropertyOptions: [CopyPropertyOption] {
        didSet {
            guard oldValue != copyPropertyOptions else { return }
            Self.encodeJSON(copyPropertyOptions, forKey: PreferencesStorageKey.copyProperties, in: defaults)
            onChange?()
        }
    }

    public var copyIncludePropertyNames: Bool {
        didSet {
            guard oldValue != copyIncludePropertyNames else { return }
            defaults.set(copyIncludePropertyNames, forKey: PreferencesStorageKey.copyIncludePropertyNames)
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

    public init(defaults: UserDefaults = .standard, reduceTransparency: Bool = false) {
        self.defaults = defaults
        self.reduceTransparency = reduceTransparency

        if let iconString = defaults.string(forKey: PreferencesStorageKey.reminderMenuBarIcon),
           let icon = RmbIcon(rawValue: iconString) {
            self.reminderMenuBarIcon = icon
        } else {
            self.reminderMenuBarIcon = .defaultIcon
        }

        self.calendarIdentifiersFilter = defaults.stringArray(
            forKey: PreferencesStorageKey.calendarIdentifiersFilter
        )
        self.calendarIdentifierForSaving = defaults.string(
            forKey: PreferencesStorageKey.calendarIdentifierForSaving
        )
        self.tagsFilter = defaults.stringArray(forKey: PreferencesStorageKey.tagsFilter) ?? []

        self.autoSuggestToday = defaults.bool(forKey: PreferencesStorageKey.autoSuggestTodayForNewReminders)
        self.closePopoverAfterCreatingReminder = defaults.bool(
            forKey: PreferencesStorageKey.closePopoverAfterCreatingReminder
        )

        if let schemeString = defaults.string(forKey: PreferencesStorageKey.rmbColorScheme),
           let scheme = RmbColorScheme(rawValue: schemeString) {
            self.rmbColorScheme = scheme
        } else {
            self.rmbColorScheme = .system
        }

        self.preferTransparentBackground = Self.boolWithDefaultTrue(
            forKey: PreferencesStorageKey.preferTransparentBackground,
            in: defaults
        )
        self.showRemindersWithDueDateOnTop = Self.boolWithDefaultTrue(
            forKey: PreferencesStorageKey.showRemindersWithDueDateOnTop,
            in: defaults
        )
        self.sortRemindersByFlagAndPriority = Self.boolWithDefaultTrue(
            forKey: PreferencesStorageKey.sortRemindersByFlagAndPriority,
            in: defaults
        )
        self.reminderSortingOrder = Self.decodeJSON(
            RmbSortingOrder.self,
            forKey: PreferencesStorageKey.reminderSortingOrder,
            in: defaults
        ) ?? .newestFirst

        self.showExternalLinksInReminderItem = defaults.bool(
            forKey: PreferencesStorageKey.showExternalLinksInReminderItem
        )
        self.showNotesInReminderItem = defaults.bool(forKey: PreferencesStorageKey.showNotesInReminderItem)
        self.completionAnimationEnabled = Self.boolWithDefaultTrue(
            forKey: PreferencesStorageKey.completionAnimationEnabled,
            in: defaults
        )

        self.menuBarCounterType = Self.decodeJSON(
            RmbMenuBarCounterType.self,
            forKey: PreferencesStorageKey.menuBarCounterType,
            in: defaults
        ) ?? .today
        self.filterMenuBarContentByCalendar = defaults.bool(
            forKey: PreferencesStorageKey.filterMenuBarContentByCalendar
        )
        self.hideMenuBarIconWhenContentIsShown = defaults.bool(
            forKey: PreferencesStorageKey.hideMenuBarIconWhenContentIsShown
        )
        self.menuBarReminderPreviewEnabled = defaults.bool(
            forKey: PreferencesStorageKey.menuBarReminderPreviewEnabled
        )
        self.menuBarReminderPreviewTimeAhead = Self.decodeJSON(
            RmbMenuBarPreviewTimeAhead.self,
            forKey: PreferencesStorageKey.menuBarReminderPreviewTimeAhead,
            in: defaults
        ) ?? .fifteenMinutes

        let savedMaxLength = defaults.integer(forKey: PreferencesStorageKey.menuBarReminderPreviewMaxLength)
        self.menuBarReminderPreviewMaxLength = savedMaxLength > 0 ? savedMaxLength : 10

        self.hideCounterWhenReminderPreviewIsShown = defaults.bool(
            forKey: PreferencesStorageKey.hideCounterWhenReminderPreviewIsShown
        )
        self.menuBarReminderPreviewShowTodayReminders = defaults.bool(
            forKey: PreferencesStorageKey.menuBarReminderPreviewShowTodayReminders
        )

        if let savedCopy = Self.decodeJSON(
            [CopyPropertyOption].self,
            forKey: PreferencesStorageKey.copyProperties,
            in: defaults
        ) {
            self.copyPropertyOptions = CopyProperty.reconciledOptions(from: savedCopy)
        } else {
            self.copyPropertyOptions = CopyProperty.defaultOptions
        }
        self.copyIncludePropertyNames = defaults.bool(forKey: PreferencesStorageKey.copyIncludePropertyNames)

        if let modeString = defaults.string(forKey: PreferencesStorageKey.groupingMode),
           let mode = GroupingMode(rawValue: modeString) {
            self.groupingMode = mode
        } else {
            self.groupingMode = .schedule
        }
        self.showCompletedReminders = defaults.bool(forKey: PreferencesStorageKey.showCompletedReminders)
    }

    // MARK: - Helpers

    private static func boolWithDefaultTrue(forKey key: String, in defaults: UserDefaults) -> Bool {
        guard defaults.object(forKey: key) != nil else { return true }
        return defaults.bool(forKey: key)
    }

    private static func decodeJSON<T: Decodable>(
        _ type: T.Type,
        forKey key: String,
        in defaults: UserDefaults
    ) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func encodeJSON<T: Encodable>(
        _ value: T,
        forKey key: String,
        in defaults: UserDefaults
    ) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
