import Foundation

public enum ReminderCopyFormatter: Sendable {
    public static func format(
        reminder: ReminderSnapshot,
        listTitle: String?,
        options: [CopyPropertyOption],
        includePropertyNames: Bool,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        let attachedUrl = reminder.externalLinks.first(where: { $0.source == .attached })?.url
            ?? reminder.externalLinks.first?.url
        let dateText: String
        if let dueDate = reminder.dueDate {
            dateText = formatDate(dueDate, hasTime: reminder.hasTime, locale: locale, calendar: calendar)
        } else {
            dateText = ""
        }

        let variables: [CopyProperty: String] = [
            .title: reminder.title,
            .notes: reminder.notes ?? "",
            .date: dateText,
            .priority: reminder.priority == .none ? "" : reminder.priority.displayTitle,
            .list: listTitle ?? "",
            .url: attachedUrl?.absoluteString ?? "",
            .tags: reminder.tags.map { "#\($0.name)" }.joined(separator: " "),
        ]

        return buildFormattedText(
            options: options,
            variables: variables,
            includePropertyNames: includePropertyNames
        )
    }

    public static func previewText(
        options: [CopyPropertyOption],
        includePropertyNames: Bool,
        now: Date = Date(),
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let sampleDate = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: tomorrow) ?? tomorrow

        let sampleVariables: [CopyProperty: String] = [
            .title: "Buy groceries",
            .notes: "Milk, eggs, and sourdough bread",
            .date: formatDate(sampleDate, hasTime: true, locale: locale, calendar: calendar),
            .priority: ReminderPriority.high.displayTitle,
            .list: "Personal",
            .url: "https://example.com/recipe",
            .tags: "#shopping #errands",
        ]

        return buildFormattedText(
            options: options,
            variables: sampleVariables,
            includePropertyNames: includePropertyNames
        )
    }

    private static func buildFormattedText(
        options: [CopyPropertyOption],
        variables: [CopyProperty: String],
        includePropertyNames: Bool
    ) -> String {
        options
            .filter(\.isEnabled)
            .compactMap { option -> String? in
                guard let value = variables[option.property], !value.isEmpty else {
                    return nil
                }
                if includePropertyNames {
                    return "\(option.property.displayName): \(value)"
                }
                return value
            }
            .joined(separator: "\n")
    }

    private static func formatDate(
        _ date: Date,
        hasTime: Bool,
        locale: Locale,
        calendar: Calendar
    ) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.calendar = calendar
        dateFormatter.locale = locale
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .none
        let dateString = dateFormatter.string(from: date)

        guard hasTime else {
            return dateString
        }

        dateFormatter.dateStyle = .none
        dateFormatter.dateFormat = DateFormatter.dateFormat(fromTemplate: "jm", options: 0, locale: locale)
        let timeString = dateFormatter.string(from: date)
        return "\(dateString), \(timeString)"
    }
}
