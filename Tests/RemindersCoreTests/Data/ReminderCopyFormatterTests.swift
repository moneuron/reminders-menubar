import Foundation
import RemindersCore
import Testing

@Suite("ReminderCopyFormatter")
struct ReminderCopyFormatterTests {
    @Test("Formats enabled reminder properties with and without property names")
    func formatsProperties() {
        let reminder = ReminderSnapshot(
            id: "r1",
            calendarId: "l1",
            title: "Ship v1.0",
            notes: "Verify entitlements",
            priority: .high,
            tags: [ReminderTag("release"), ReminderTag("mac")],
            externalLinks: [ExternalLink(url: URL(string: "https://example.com")!, source: .attached)]
        )

        let options = [
            CopyPropertyOption(property: .title, isEnabled: true),
            CopyPropertyOption(property: .list, isEnabled: true),
            CopyPropertyOption(property: .priority, isEnabled: true),
            CopyPropertyOption(property: .tags, isEnabled: true),
            CopyPropertyOption(property: .url, isEnabled: true),
            CopyPropertyOption(property: .notes, isEnabled: false),
        ]

        let plain = ReminderCopyFormatter.format(
            reminder: reminder,
            listTitle: "Work",
            options: options,
            includePropertyNames: false
        )
        #expect(plain == "Ship v1.0\nWork\nHigh\n#release #mac\nhttps://example.com")

        let labeled = ReminderCopyFormatter.format(
            reminder: reminder,
            listTitle: "Work",
            options: options,
            includePropertyNames: true
        )
        #expect(labeled == "Title: Ship v1.0\nList: Work\nPriority: High\nTags: #release #mac\nURL: https://example.com")
    }

    @Test("Preview text renders sample output respecting options")
    func previewTextRenders() {
        let options = [
            CopyPropertyOption(property: .title, isEnabled: true),
            CopyPropertyOption(property: .list, isEnabled: true),
        ]
        let preview = ReminderCopyFormatter.previewText(options: options, includePropertyNames: true)
        #expect(preview == "Title: Buy groceries\nList: Personal")
    }
}
