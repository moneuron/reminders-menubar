import Foundation

public enum ReminderCopyFormatter: Sendable {
    public static func format(
        reminder: ReminderSnapshot,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        var lines: [String] = []

        let title = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            lines.append(title)
        }

        if let notes = reminder.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            lines.append(notes)
        }

        if let dueDate = reminder.dueDate {
            lines.append(formatDate(dueDate, hasTime: reminder.hasTime, locale: locale, calendar: calendar))
        }

        if let attachedUrl = reminder.externalLinks.first(where: { $0.source == .attached })?.url
            ?? reminder.externalLinks.first?.url {
            lines.append(attachedUrl.absoluteString)
        }

        return lines.joined(separator: "\n")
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
