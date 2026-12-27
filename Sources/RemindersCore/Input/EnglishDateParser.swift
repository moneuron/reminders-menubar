import Foundation

/// Pure Swift, deterministic English natural-language date and time parser.
/// Uses explicit `now` and `calendar` injection with zero `NSDataDetector` or private KVC reliance.
public struct EnglishDateParser: Sendable {
    public struct MatchResult: Sendable, Equatable {
        public let date: Date
        public let hasTime: Bool
        public let ranges: [Range<String.Index>]
    }

    private struct Token {
        let raw: Substring
        let lower: String
        let range: Range<String.Index>
        let trimmedLower: String
        let trimmedRange: Range<String.Index>
    }

    private struct DateMatch {
        let date: Date
        let hasTime: Bool
        let tokenRange: Range<Int>
        let charRange: Range<String.Index>
        let specificity: Int
    }

    private struct TimeMatch {
        let hour: Int
        let minute: Int
        let tokenRange: Range<Int>
        let charRange: Range<String.Index>
    }

    private static let months: [String: Int] = [
        "jan": 1, "january": 1,
        "feb": 2, "february": 2,
        "mar": 3, "march": 3,
        "apr": 4, "april": 4,
        "may": 5,
        "jun": 6, "june": 6,
        "jul": 7, "july": 7,
        "aug": 8, "august": 8,
        "sep": 9, "sept": 9, "september": 9,
        "oct": 10, "october": 10,
        "nov": 11, "november": 11,
        "dec": 12, "december": 12,
    ]

    /// Calendar weekday numbers: Sunday = 1 ... Saturday = 7.
    private static let weekdays: [String: Int] = [
        "sun": 1, "sunday": 1,
        "mon": 2, "monday": 2,
        "tue": 3, "tues": 3, "tuesday": 3,
        "wed": 4, "weds": 4, "wednesday": 4,
        "thu": 5, "thur": 5, "thurs": 5, "thursday": 5,
        "fri": 6, "friday": 6,
        "sat": 7, "saturday": 7,
    ]

    public init() {}

    public func parse(
        in text: String,
        excluding excludedRanges: [Range<String.Index>] = [],
        now: Date,
        calendar: Calendar
    ) -> MatchResult? {
        let rawTokens = InputTextNormalizer.whitespaceTokens(in: text)
        guard !rawTokens.isEmpty else { return nil }

        let tokens: [Token] = rawTokens.map { sub, range in
            let (trimmed, trimmedRange) = trimOuterPunctuation(in: text, range: range)
            return Token(
                raw: sub,
                lower: sub.lowercased(),
                range: range,
                trimmedLower: trimmed.lowercased(),
                trimmedRange: trimmedRange
            )
        }

        let isExcluded: [Bool] = tokens.map { token in
            excludedRanges.contains { $0.overlaps(token.range) }
        }

        // First scan for a date expression (including combined relative expressions like "in 2 hours" or "tonight").
        let dateMatch = findBestDateMatch(in: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar)

        // If the date match already carries a time (e.g., "in 2 hours" or "tonight"), check if there is also an explicit clock time.
        var usedMask = isExcluded
        if let dm = dateMatch {
            for idx in dm.tokenRange {
                usedMask[idx] = true
            }
        }

        let timeMatch = findFirstTimeMatch(in: text, tokens: tokens, isExcluded: usedMask)

        if let dm = dateMatch, let tm = timeMatch {
            guard let combined = calendar.date(
                bySettingHour: tm.hour,
                minute: tm.minute,
                second: 0,
                of: dm.date
            ) else {
                return MatchResult(date: dm.date, hasTime: dm.hasTime, ranges: [dm.charRange])
            }
            let ranges = mergeAdjacentRanges(
                dm.charRange,
                tm.charRange,
                tokenRangeA: dm.tokenRange,
                tokenRangeB: tm.tokenRange,
                in: text
            )
            return MatchResult(date: combined, hasTime: true, ranges: ranges)
        }

        if let dm = dateMatch {
            return MatchResult(date: dm.date, hasTime: dm.hasTime, ranges: [dm.charRange])
        }

        if let tm = timeMatch {
            guard let candidateToday = calendar.date(
                bySettingHour: tm.hour,
                minute: tm.minute,
                second: 0,
                of: now
            ) else {
                return nil
            }
            let resolvedDate: Date
            if candidateToday < now, let tomorrow = calendar.date(byAdding: .day, value: 1, to: candidateToday) {
                resolvedDate = tomorrow
            } else {
                resolvedDate = candidateToday
            }
            return MatchResult(date: resolvedDate, hasTime: true, ranges: [tm.charRange])
        }

        return nil
    }

    // MARK: - Date Matching

    private func findBestDateMatch(
        in text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        var best: DateMatch?

        func consider(_ candidate: DateMatch?) {
            guard let candidate else { return }
            if let existing = best {
                if candidate.specificity > existing.specificity {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }

        for i in tokens.indices {
            if isExcluded[i] { continue }

            consider(matchRelativeDuration(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
            consider(matchNamedDayOrPartOfDay(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
            consider(matchWeekday(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
            consider(matchMonthDay(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
            consider(matchDayMonth(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
            consider(matchNumericDate(at: i, text: text, tokens: tokens, isExcluded: isExcluded, now: now, calendar: calendar))
        }

        return best
    }

    private func matchRelativeDuration(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        guard tokens[index].trimmedLower == "in",
              index + 2 < tokens.count,
              !isExcluded[index + 1],
              !isExcluded[index + 2] else {
            return nil
        }

        let amountWord = tokens[index + 1].trimmedLower
        let amount: Int?
        switch amountWord {
        case "a", "an":
            amount = 1
        default:
            amount = Int(amountWord)
        }
        guard let value = amount, value > 0, value <= 9_999 else { return nil }

        let unit = tokens[index + 2].trimmedLower
        let component: Calendar.Component
        let hasTime: Bool

        switch unit {
        case "min", "mins", "minute", "minutes":
            component = .minute
            hasTime = true
        case "hr", "hrs", "hour", "hours":
            component = .hour
            hasTime = true
        case "day", "days":
            component = .day
            hasTime = false
        case "wk", "wks", "week", "weeks":
            component = .weekOfYear
            hasTime = false
        case "mo", "mos", "month", "months":
            component = .month
            hasTime = false
        case "yr", "yrs", "year", "years":
            component = .year
            hasTime = false
        default:
            return nil
        }

        guard let target = calendar.date(byAdding: component, value: value, to: now) else { return nil }
        let finalDate = hasTime ? target : calendar.startOfDay(for: target)
        let span = tokens[index].range.lowerBound..<tokens[index + 2].trimmedRange.upperBound
        return DateMatch(
            date: finalDate,
            hasTime: hasTime,
            tokenRange: index..<(index + 3),
            charRange: span,
            specificity: 90
        )
    }

    private func matchNamedDayOrPartOfDay(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        let word = tokens[index].trimmedLower
        let startOfToday = calendar.startOfDay(for: now)

        // Two-word phrases: "this morning", "this afternoon", "this evening", "next week", "next month", "next year", "tomorrow morning", etc.
        if index + 1 < tokens.count && !isExcluded[index + 1] {
            let nextWord = tokens[index + 1].trimmedLower
            if word == "this" {
                if let hour = partOfDayHour(nextWord),
                   let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: startOfToday) {
                    let span = tokens[index].range.lowerBound..<tokens[index + 1].trimmedRange.upperBound
                    return DateMatch(date: date, hasTime: true, tokenRange: index..<(index + 2), charRange: span, specificity: 85)
                }
            } else if word == "next" {
                let offset: (Calendar.Component, Int)? = switch nextWord {
                case "week": (.day, 7)
                case "month": (.month, 1)
                case "year": (.year, 1)
                default: nil
                }
                if let (comp, val) = offset, let date = calendar.date(byAdding: comp, value: val, to: startOfToday) {
                    let span = tokens[index].range.lowerBound..<tokens[index + 1].trimmedRange.upperBound
                    return DateMatch(date: date, hasTime: false, tokenRange: index..<(index + 2), charRange: span, specificity: 80)
                }
            } else if (word == "tomorrow" || word == "tmr" || word == "tmrw"),
                      let hour = partOfDayHour(nextWord),
                      let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday),
                      let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow) {
                let span = tokens[index].range.lowerBound..<tokens[index + 1].trimmedRange.upperBound
                return DateMatch(date: date, hasTime: true, tokenRange: index..<(index + 2), charRange: span, specificity: 85)
            }
        }

        // Single-word relative days
        switch word {
        case "today", "tod":
            return DateMatch(
                date: startOfToday,
                hasTime: false,
                tokenRange: index..<(index + 1),
                charRange: tokens[index].trimmedRange,
                specificity: 75
            )
        case "tonight":
            guard let date = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: startOfToday) else { return nil }
            return DateMatch(
                date: date,
                hasTime: true,
                tokenRange: index..<(index + 1),
                charRange: tokens[index].trimmedRange,
                specificity: 80
            )
        case "tomorrow", "tmr", "tmrw":
            guard let date = calendar.date(byAdding: .day, value: 1, to: startOfToday) else { return nil }
            return DateMatch(
                date: date,
                hasTime: false,
                tokenRange: index..<(index + 1),
                charRange: tokens[index].trimmedRange,
                specificity: 75
            )
        case "yesterday":
            guard let date = calendar.date(byAdding: .day, value: -1, to: startOfToday) else { return nil }
            return DateMatch(
                date: date,
                hasTime: false,
                tokenRange: index..<(index + 1),
                charRange: tokens[index].trimmedRange,
                specificity: 75
            )
        default:
            return nil
        }
    }

    private func partOfDayHour(_ word: String) -> Int? {
        switch word {
        case "morning": 9
        case "afternoon": 14
        case "evening": 18
        case "night": 20
        default: nil
        }
    }

    private func matchWeekday(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        let word = tokens[index].trimmedLower
        guard let targetWeekday = Self.weekdays[word] else { return nil }

        var startIndex = index
        var modifier: String?

        if index > 0 && !isExcluded[index - 1] {
            let prev = tokens[index - 1].trimmedLower
            if prev == "next" || prev == "this" || prev == "on" {
                modifier = prev
                startIndex = index - 1
                // Handle "on next friday" / "on this friday"
                if (prev == "next" || prev == "this"),
                   index > 1,
                   !isExcluded[index - 2],
                   tokens[index - 2].trimmedLower == "on" {
                    startIndex = index - 2
                }
            }
        }

        let startOfToday = calendar.startOfDay(for: now)
        let currentWeekday = calendar.component(.weekday, from: startOfToday)
        var delta = targetWeekday - currentWeekday

        switch modifier {
        case "this":
            if delta < 0 { delta += 7 }
        case "next":
            if delta <= 0 {
                delta += 7
            } else {
                // "next friday" when today is earlier in the week advances to next week's Friday
                delta += 7
            }
        default:
            // Bare weekday or "on friday": strictly upcoming occurrence (if same weekday, +7 days)
            if delta <= 0 { delta += 7 }
        }

        guard let date = calendar.date(byAdding: .day, value: delta, to: startOfToday) else { return nil }
        let span = tokens[startIndex].range.lowerBound..<tokens[index].trimmedRange.upperBound
        let specificity = modifier != nil ? 78 : 70
        return DateMatch(
            date: date,
            hasTime: false,
            tokenRange: startIndex..<(index + 1),
            charRange: span,
            specificity: specificity
        )
    }

    private func matchMonthDay(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        guard let month = Self.months[tokens[index].trimmedLower],
              index + 1 < tokens.count,
              !isExcluded[index + 1],
              let day = parseOrdinalDay(tokens[index + 1].trimmedLower) else {
            return nil
        }

        var startIndex = index
        if index > 0 && !isExcluded[index - 1] && tokens[index - 1].trimmedLower == "on" {
            startIndex = index - 1
        }

        var endIndex = index + 1
        var explicitYear: Int?
        if index + 2 < tokens.count && !isExcluded[index + 2],
           let year = parseFourDigitYear(tokens[index + 2].trimmedLower) {
            explicitYear = year
            endIndex = index + 2
        }

        guard let date = resolveCalendarDate(month: month, day: day, explicitYear: explicitYear, now: now, calendar: calendar) else {
            return nil
        }

        let span = tokens[startIndex].range.lowerBound..<tokens[endIndex].trimmedRange.upperBound
        return DateMatch(
            date: date,
            hasTime: false,
            tokenRange: startIndex..<(endIndex + 1),
            charRange: span,
            specificity: explicitYear != nil ? 96 : 92
        )
    }

    private func matchDayMonth(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        guard let day = parseOrdinalDay(tokens[index].trimmedLower) else { return nil }

        var monthIndex = index + 1
        if monthIndex < tokens.count && !isExcluded[monthIndex] && tokens[monthIndex].trimmedLower == "of" {
            monthIndex += 1
        }

        guard monthIndex < tokens.count,
              !isExcluded[monthIndex],
              let month = Self.months[tokens[monthIndex].trimmedLower] else {
            return nil
        }

        var startIndex = index
        if index > 0 && !isExcluded[index - 1] && tokens[index - 1].trimmedLower == "on" {
            startIndex = index - 1
        }

        var endIndex = monthIndex
        var explicitYear: Int?
        if monthIndex + 1 < tokens.count && !isExcluded[monthIndex + 1],
           let year = parseFourDigitYear(tokens[monthIndex + 1].trimmedLower) {
            explicitYear = year
            endIndex = monthIndex + 1
        }

        guard let date = resolveCalendarDate(month: month, day: day, explicitYear: explicitYear, now: now, calendar: calendar) else {
            return nil
        }

        let span = tokens[startIndex].range.lowerBound..<tokens[endIndex].trimmedRange.upperBound
        return DateMatch(
            date: date,
            hasTime: false,
            tokenRange: startIndex..<(endIndex + 1),
            charRange: span,
            specificity: explicitYear != nil ? 96 : 92
        )
    }

    private func matchNumericDate(
        at index: Int,
        text: String,
        tokens: [Token],
        isExcluded: [Bool],
        now: Date,
        calendar: Calendar
    ) -> DateMatch? {
        let word = tokens[index].trimmedLower
        var startIndex = index
        let hasLeadingOn = index > 0 && !isExcluded[index - 1] && tokens[index - 1].trimmedLower == "on"
        if hasLeadingOn {
            startIndex = index - 1
        }

        // ISO: YYYY-MM-DD
        let dashParts = word.split(separator: "-", omittingEmptySubsequences: false)
        if dashParts.count == 3,
           dashParts[0].count == 4,
           let year = Int(dashParts[0]),
           let month = Int(dashParts[1]),
           let day = Int(dashParts[2]),
           (1...12).contains(month),
           (1...31).contains(day),
           let date = resolveCalendarDate(month: month, day: day, explicitYear: year, now: now, calendar: calendar) {
            let span = tokens[startIndex].range.lowerBound..<tokens[index].trimmedRange.upperBound
            return DateMatch(date: date, hasTime: false, tokenRange: startIndex..<(index + 1), charRange: span, specificity: 98)
        }

        // US slash format: M/D/YYYY, M/D/YY, or M/D
        let slashParts = word.split(separator: "/", omittingEmptySubsequences: false)
        if slashParts.count == 3,
           let month = Int(slashParts[0]),
           let day = Int(slashParts[1]),
           let rawYear = Int(slashParts[2]),
           (1...12).contains(month),
           (1...31).contains(day) {
            let year: Int
            if slashParts[2].count == 4 {
                year = rawYear
            } else if slashParts[2].count == 2 {
                year = 2_000 + rawYear
            } else {
                return nil
            }
            guard let date = resolveCalendarDate(month: month, day: day, explicitYear: year, now: now, calendar: calendar) else {
                return nil
            }
            let span = tokens[startIndex].range.lowerBound..<tokens[index].trimmedRange.upperBound
            return DateMatch(date: date, hasTime: false, tokenRange: startIndex..<(index + 1), charRange: span, specificity: 96)
        }

        if slashParts.count == 2,
           let month = Int(slashParts[0]),
           let day = Int(slashParts[1]),
           (1...12).contains(month),
           (1...31).contains(day) {
            // Avoid mistaking common cooking/measurement fractions like "1/2" or "3/4" when not preceded by "on"
            let looksLikeFraction = !hasLeadingOn && (
                (month == 1 && (day == 2 || day == 3 || day == 4 || day == 8)) ||
                (month == 2 && day == 3) ||
                (month == 3 && (day == 4 || day == 8))
            )
            if looksLikeFraction {
                return nil
            }
            guard let date = resolveCalendarDate(month: month, day: day, explicitYear: nil, now: now, calendar: calendar) else {
                return nil
            }
            let span = tokens[startIndex].range.lowerBound..<tokens[index].trimmedRange.upperBound
            return DateMatch(
                date: date,
                hasTime: false,
                tokenRange: startIndex..<(index + 1),
                charRange: span,
                specificity: hasLeadingOn ? 88 : 60
            )
        }

        return nil
    }

    // MARK: - Time Matching

    private func findFirstTimeMatch(
        in text: String,
        tokens: [Token],
        isExcluded: [Bool]
    ) -> TimeMatch? {
        for i in tokens.indices {
            if isExcluded[i] { continue }

            let word = tokens[i].trimmedLower

            // Named times: "noon", "midnight"
            if word == "noon" || word == "midnight" {
                let hour = (word == "noon") ? 12 : 0
                let startIndex = consumeLeadingAt(before: i, tokens: tokens, isExcluded: isExcluded)
                let span = tokens[startIndex].range.lowerBound..<tokens[i].trimmedRange.upperBound
                return TimeMatch(hour: hour, minute: 0, tokenRange: startIndex..<(i + 1), charRange: span)
            }

            // Combined 12-hour: "9am", "9:30pm", "12:05am"
            if let (hour, minute) = parseClock12h(word) {
                let startIndex = consumeLeadingAt(before: i, tokens: tokens, isExcluded: isExcluded)
                let span = tokens[startIndex].range.lowerBound..<tokens[i].trimmedRange.upperBound
                return TimeMatch(hour: hour, minute: minute, tokenRange: startIndex..<(i + 1), charRange: span)
            }

            // Split 12-hour: "9 am", "9:30 pm"
            if i + 1 < tokens.count && !isExcluded[i + 1] {
                let suffix = tokens[i + 1].trimmedLower
                if (suffix == "am" || suffix == "pm"),
                   let (hour, minute) = parseClock12h(word + suffix) {
                    let startIndex = consumeLeadingAt(before: i, tokens: tokens, isExcluded: isExcluded)
                    let span = tokens[startIndex].range.lowerBound..<tokens[i + 1].trimmedRange.upperBound
                    return TimeMatch(hour: hour, minute: minute, tokenRange: startIndex..<(i + 2), charRange: span)
                }
            }

            // 24-hour clock: "14:30", "09:00", "9:15"
            if let (hour, minute) = parseClock24h(word) {
                let startIndex = consumeLeadingAt(before: i, tokens: tokens, isExcluded: isExcluded)
                let span = tokens[startIndex].range.lowerBound..<tokens[i].trimmedRange.upperBound
                return TimeMatch(hour: hour, minute: minute, tokenRange: startIndex..<(i + 1), charRange: span)
            }

            // "at 5" / "at 14" (bare hour ONLY when preceded by "at")
            if word == "at",
               i + 1 < tokens.count,
               !isExcluded[i + 1],
               let bareHour = Int(tokens[i + 1].trimmedLower),
               (0...23).contains(bareHour) {
                let span = tokens[i].range.lowerBound..<tokens[i + 1].trimmedRange.upperBound
                return TimeMatch(hour: bareHour, minute: 0, tokenRange: i..<(i + 2), charRange: span)
            }
        }
        return nil
    }

    private func consumeLeadingAt(before index: Int, tokens: [Token], isExcluded: [Bool]) -> Int {
        if index > 0 && !isExcluded[index - 1] && tokens[index - 1].trimmedLower == "at" {
            return index - 1
        }
        return index
    }

    private func parseClock12h(_ word: String) -> (Int, Int)? {
        let isAM: Bool
        let core: Substring
        if word.hasSuffix("am") {
            isAM = true
            core = word.dropLast(2)
        } else if word.hasSuffix("pm") {
            isAM = false
            core = word.dropLast(2)
        } else {
            return nil
        }

        guard !core.isEmpty else { return nil }
        let parts = core.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }

        guard let rawHour = Int(parts[0]), (1...12).contains(rawHour) else { return nil }
        let minute: Int
        if parts.count == 2 {
            guard parts[1].count == 2, let m = Int(parts[1]), (0...59).contains(m) else { return nil }
            minute = m
        } else {
            minute = 0
        }

        let hour24: Int
        if isAM {
            hour24 = (rawHour == 12) ? 0 : rawHour
        } else {
            hour24 = (rawHour == 12) ? 12 : rawHour + 12
        }
        return (hour24, minute)
    }

    private func parseClock24h(_ word: String) -> (Int, Int)? {
        let parts = word.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].count <= 2,
              parts[1].count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        return (hour, minute)
    }

    // MARK: - Helpers

    private func parseOrdinalDay(_ word: String) -> Int? {
        var core = Substring(word)
        for suffix in ["st", "nd", "rd", "th"] where core.hasSuffix(suffix) {
            core = core.dropLast(2)
            break
        }
        guard !core.isEmpty, core.count <= 2, let day = Int(core), (1...31).contains(day) else {
            return nil
        }
        return day
    }

    private func parseFourDigitYear(_ word: String) -> Int? {
        guard word.count == 4, let year = Int(word), (1970...2999).contains(year) else {
            return nil
        }
        return year
    }

    private func resolveCalendarDate(
        month: Int,
        day: Int,
        explicitYear: Int?,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        let startOfToday = calendar.startOfDay(for: now)
        let currentYear = calendar.component(.year, from: startOfToday)
        let year = explicitYear ?? currentYear

        func makeDate(year: Int) -> Date? {
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = 0
            comps.minute = 0
            comps.second = 0
            guard let date = calendar.date(from: comps) else { return nil }
            // Verify calendar didn't roll invalid date like Feb 30 into Mar 2
            guard calendar.component(.month, from: date) == month,
                  calendar.component(.day, from: date) == day else {
                return nil
            }
            return date
        }

        guard let candidate = makeDate(year: year) else { return nil }

        // If no year was specified and the date is strictly earlier than today, assume next year.
        if explicitYear == nil && candidate < startOfToday {
            return makeDate(year: year + 1) ?? candidate
        }
        return candidate
    }

    private func trimOuterPunctuation(
        in text: String,
        range: Range<String.Index>
    ) -> (Substring, Range<String.Index>) {
        var start = range.lowerBound
        var end = range.upperBound

        let trimChars = CharacterSet(charactersIn: ",.;!?()[]{}\"'")

        while start < end {
            let scalar = text[start].unicodeScalars
            if scalar.count == 1, let first = scalar.first, trimChars.contains(first) {
                start = text.index(after: start)
            } else {
                break
            }
        }

        while end > start {
            let prev = text.index(before: end)
            let scalar = text[prev].unicodeScalars
            if scalar.count == 1, let first = scalar.first, trimChars.contains(first) {
                end = prev
            } else {
                break
            }
        }

        return (text[start..<end], start..<end)
    }

    private func mergeAdjacentRanges(
        _ rangeA: Range<String.Index>,
        _ rangeB: Range<String.Index>,
        tokenRangeA: Range<Int>,
        tokenRangeB: Range<Int>,
        in text: String
    ) -> [Range<String.Index>] {
        let (firstChar, secondChar, firstTok, secondTok) = rangeA.lowerBound <= rangeB.lowerBound
            ? (rangeA, rangeB, tokenRangeA, tokenRangeB)
            : (rangeB, rangeA, tokenRangeB, tokenRangeA)

        if firstTok.upperBound == secondTok.lowerBound {
            return [firstChar.lowerBound..<secondChar.upperBound]
        }
        return [firstChar, secondChar]
    }
}
