import Foundation

@MainActor
public protocol PreferencesStoreProtocol: AnyObject {
    var reminderMenuBarIcon: RmbIcon { get set }
    var calendarIdentifiersFilter: [String]? { get set }
    var calendarIdentifierForSaving: String? { get set }
    var tagsFilter: [String] { get set }
    var autoSuggestToday: Bool { get set }
    var closePopoverAfterCreatingReminder: Bool { get set }
    var rmbColorScheme: RmbColorScheme { get set }
    var preferTransparentBackground: Bool { get set }
    var reduceTransparency: Bool { get set }
    var isTransparencyEnabled: Bool { get }
    var showRemindersWithDueDateOnTop: Bool { get set }
    var sortRemindersByFlagAndPriority: Bool { get set }
    var reminderSortingOrder: RmbSortingOrder { get set }
    var showExternalLinksInReminderItem: Bool { get set }
    var showNotesInReminderItem: Bool { get set }
    var completionAnimationEnabled: Bool { get set }
    var menuBarCounterType: RmbMenuBarCounterType { get set }
    var filterMenuBarContentByCalendar: Bool { get set }
    var hideMenuBarIconWhenContentIsShown: Bool { get set }
    var menuBarReminderPreviewEnabled: Bool { get set }
    var menuBarReminderPreviewTimeAhead: RmbMenuBarPreviewTimeAhead { get set }
    var menuBarReminderPreviewMaxLength: Int { get set }
    var hideCounterWhenReminderPreviewIsShown: Bool { get set }
    var menuBarReminderPreviewShowTodayReminders: Bool { get set }
    var copyPropertyOptions: [CopyPropertyOption] { get set }
    var copyIncludePropertyNames: Bool { get set }
    var groupingMode: GroupingMode { get set }
    var showCompletedReminders: Bool { get set }
    var onChange: (() -> Void)? { get set }
}
