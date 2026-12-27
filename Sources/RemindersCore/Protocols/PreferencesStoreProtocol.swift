import Foundation

@MainActor
public protocol PreferencesStoreProtocol: AnyObject {
    var menuBarDisplayMode: MenuBarDisplayMode { get set }
    var calendarIdentifierForSaving: String? { get set }
    var calendarIdentifiersFilter: [String]? { get set }
    var tagsFilter: [String] { get set }
    var groupingMode: GroupingMode { get set }
    var showCompletedReminders: Bool { get set }
    var reduceTransparency: Bool { get set }
    var isTransparencyEnabled: Bool { get }
    var onChange: (() -> Void)? { get set }
}
