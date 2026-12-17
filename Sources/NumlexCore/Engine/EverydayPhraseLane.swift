import Foundation

/// Whether the line must be read in full (`evaluateQuestion`). A sheet keeps a number from a line of prose (`room
/// 101`); a question asked of a launcher must not, so word stripping and the bare `m` = million suffix are off.
public enum QuestionMode {
    @TaskLocal public static var wholeInput = false
}

/// The everyday phrases a launcher is asked (cloud-craft-ai fork, tier 1): days between dates, relative days, calendar
/// facts, rounding, compound units, magnitudes in words, money across currencies and at a given rate. Each phrase is
/// either answered from the calendar or rewritten into notation the engine already reads, and that notation answers
/// it. A phrase owns its line only when it reads the whole line; otherwise the line keeps every other lane.
enum EverydayPhraseLane {
    typealias Evaluate = (_ line: String, _ rates: Rates) -> LineResult?

    static func tryLine(_ raw: String, rates: Rates, now: Date, calendar: Calendar,
                        evaluate: Evaluate) -> LineResult? {
        var line = raw.trimmingCharacters(in: .whitespaces)
        while line.hasSuffix("?") { line.removeLast() }
        guard !line.isEmpty, line.count <= 160 else { return nil }
        let lower = line.lowercased()
        let today = calendar.startOfDay(for: now)
        func eval(_ s: String) -> LineResult? { evaluate(s, rates) }
        func answered(_ r: LineResult?) -> LineResult? {
            switch r { case .none, .error?, .skip?, .blank?, .title?: nil; default: r }
        }

        // MARK: Rewrites into notation the engine reads

        // "3 million + 10%", "2.5 billion / 1000"
        let magnitudes = ["thousand": "1000", "million": "1000000", "billion": "1000000000", "trillion": "1000000000000"]
        // A sheet keeps upstream's reading of these (an error, never a dropped word); a question reads them.
        let question = QuestionMode.wholeInput
        if question, lower.firstMatch(of: /\d\s+(thousand|million|billion|trillion)\b/) != nil {
            let rewritten = line.replacing(/(\d+(?:\.\d+)?)\s+([Tt]housand|[Mm]illion|[Bb]illion|[Tt]rillion)\b/) { r in
                "(\(r.1)*\(magnitudes[r.2.lowercased()]!))"
            }
            return answered(eval(rewritten))
        }
        // "5 ft 10 in to cm", "6 lb 4 oz in kg": two adjacent quantities of one dimension are their sum.
        if let m = lower.wholeMatch(of: /(\d+(?:\.\d+)?)\s*(ft|feet|foot|lb|lbs|pounds?|st|stone|kg|h|hours?)\s+(\d+(?:\.\d+)?)\s*(in|inch|inches|oz|ounces?|lb|lbs|pounds?|cm|g|min|minutes?)(?:\s+(in|to|as)\s+(.+))?/) {
            let pairs: [(Set<String>, Set<String>)] = [
                (["ft", "feet", "foot"], ["in", "inch", "inches"]),
                (["lb", "lbs", "pound", "pounds"], ["oz", "ounce", "ounces"]),
                (["st", "stone"], ["lb", "lbs", "pound", "pounds"]),
                (["kg"], ["g"]),
                (["h", "hour", "hours"], ["min", "minute", "minutes"]),
            ]
            let big = String(m.2), small = String(m.4)
            if pairs.contains(where: { $0.0.contains(big) && $0.1.contains(small) }) {
                let sum = "\(m.1) \(big) + \(m.3) \(small)"
                let target = m.6.map { " \(m.5!) \($0)" } ?? ""
                return answered(eval("(\(sum))" + target)) ?? answered(eval(sum + target))
            }
        }
        // A question's glued `m`: "2h 35m" is minutes, "10m" metres (a sheet reads `10m` as ten million).
        if question, !lower.contains(where: { "$€£¥".contains($0) }), lower.firstMatch(of: /\dm\b/) != nil {
            let rewritten = lower.replacing(/(\d+)h\s*(\d+)m\b/) { "\($0.1)h \($0.2)min" }
                .replacing(/(\d+(?:\.\d+)?)m\b/) { "\($0.1) m" }
            if rewritten != lower { return answered(eval(rewritten)) }
        }
        // "days in 3 weeks": the unit asked for, then the quantity.
        if let m = lower.wholeMatch(of: /(seconds|minutes|hours|days|weeks|months|years|inches|feet|cm|meters|grams|ounces)\s+in\s+(\d+(?:\.\d+)?\s*[a-z]+)/) {
            return plural(answered(eval("\(m.2) in \(m.1)")))
        }
        // "300g butter in cups": an ingredient between the amount and the target is the density phrase's "of".
        if let m = lower.wholeMatch(of: /(\d+(?:\.\d+)?)\s*(g|kg|oz|lb|lbs|ml|l|cups?|tbsp|tsp)\s+([a-z][a-z ]*?)\s+(in|to)\s+([a-z]+)/),
           !m.3.hasPrefix("of ") {
            if let r = answered(eval("\(m.1) \(m.2) of \(m.3) to \(m.5)")) { return r }
        }
        // "now in Tokyo"
        if let m = lower.wholeMatch(of: /(?:now|the time|current time)\s+in\s+(.+)/) {
            return answered(eval("time in \(m.1)"))
        }
        // "3pm in Tokyo": a clock with no place is here.
        if question, let m = lower.wholeMatch(of: /(\d{1,2}(?::\d{2})?\s*(?:am|pm)|\d{1,2}:\d{2})\s+(in|to)\s+(.+)/) {
            return answered(eval("\(m.1) \(calendar.timeZone.identifier) \(m.2) \(m.3)"))
        }
        // "3 weeks after March 14, 2019", "2 weeks before today"
        if let m = lower.wholeMatch(of: /(\d+)\s+(days?|weeks?|months?|years?)\s+(after|before|from)\s+(.+)/),
           case .date? = answered(eval(String(m.4))) {
            return answered(eval("\(m.4) \(m.3 == "before" ? "-" : "+") \(m.1) \(m.2)"))
        }
        // "10 USD + 20 EUR in GBP": a sum across currencies, converted.
        if let m = line.wholeMatch(of: /(.+[+\-].+?)\s+(?:in|to|as)\s+([A-Za-z]{3}|[$€£¥])/) {
            switch answered(eval(String(m.1))) {
            case .money(let v, let code)?:
                return answered(eval("\(v) \(code) in \(m.2)"))
            case .number(let v, let unit?, _, _)? where unit.count == 3 && unit == unit.uppercased():
                return answered(eval("\(v) \(unit) in \(m.2)"))
            default: break
            }
        }
        // "50 EUR in USD at 1.05 USD/EUR": a rate given is the rate used.
        if let m = line.wholeMatch(of: /(.+?)\s+at\s+(\d+(?:\.\d+)?)\s*([A-Za-z]{3})\s*\/\s*([A-Za-z]{3})/),
           let r = Double(m.2), r > 0 {
            let quote = m.3.uppercased(), base = m.4.uppercased()
            return answered(evaluate(String(m.1), Rates(base: base, rates: [base: 1, quote: r])))
        }

        // MARK: Rounding

        // ("round 10/3 to 2 decimals" is the round function's own phrase.)
        if !lower.hasPrefix("round "), let m = lower.wholeMatch(of: /(.+?)\s+(?:rounded\s+)?(up|down)?\s*to\s+(\d+)\s*(?:dp|decimal places?|decimals|places)/) {
            return round(eval(String(m.1)), step: pow(10, -Double(m.3)!), mode: m.2.map(String.init))
        }
        if let m = lower.wholeMatch(of: /(.+?)\s+(?:rounded\s+(up|down)?\s*)?to\s+(?:the\s+)?nearest\s+(\d+(?:\.\d+)?)/) {
            return round(eval(String(m.1)), step: Double(m.3)!, mode: m.2.map(String.init))
        }
        if let m = lower.wholeMatch(of: /(.+?)\s+rounded(?:\s+(up|down))?/) {
            return round(eval(String(m.1)), step: 1, mode: m.2.map(String.init))
        }

        // MARK: Dates

        // "4 days from now", "3 days ago", "1 month from today"
        if let m = lower.wholeMatch(of: /(\d+)\s+(day|week|month|year)s?\s+(from now|from today|later|hence|ago|before today|earlier)/),
           let n = Int(m.1) {
            let back = ["ago", "before today", "earlier"].contains(String(m.3))
            guard let d = calendar.date(byAdding: component(String(m.2)), value: back ? -n : n, to: today) else { return nil }
            return date(d, calendar: calendar, today: today)
        }
        // "next Thursday", "last monday", "this friday"
        if let m = lower.wholeMatch(of: /(next|last|this|coming)\s+(sunday|monday|tuesday|wednesday|thursday|friday|saturday)/) {
            let weekday = weekdays.firstIndex(of: String(m.2))! + 1
            guard let d = calendar.nextDate(after: today, matching: DateComponents(weekday: weekday),
                                            matchingPolicy: .nextTime, direction: m.1 == "last" ? .backward : .forward)
            else { return nil }
            return date(d, calendar: calendar, today: today)
        }
        // "days between 3 March and 30 May", "days from today to Christmas", "January 10 to February 5"
        if let m = lower.wholeMatch(of: /(?:how many\s+)?(?:days?\s+)?(?:between|from)\s+(.+?)\s+(?:and|to|until|till)\s+(.+)/) {
            if let a = day(String(m.1), eval: eval, calendar: calendar), let b = day(String(m.2), eval: eval, calendar: calendar) {
                return days(from: a, to: b, calendar: calendar)
            }
        }
        if let m = lower.wholeMatch(of: /(.+?)\s+(?:to|until|till|through)\s+(.+)/), looksLikeDate(String(m.1)), looksLikeDate(String(m.2)),
           let a = day(String(m.1), eval: eval, calendar: calendar), let b = day(String(m.2), eval: eval, calendar: calendar) {
            return days(from: a, to: b, calendar: calendar)
        }
        // "days since July 15", "days until March 3": a date with no year is the last one before, or the next after.
        if let m = lower.wholeMatch(of: /(?:how many\s+)?days?\s+(since|until|till|to|before)\s+(.+)/),
           case .date(var y, let mo, let d, let showYear)? = answered(eval(String(m.2))) {
            let since = m.1 == "since"
            func make() -> Date? { calendar.date(from: DateComponents(year: y, month: mo, day: d)) }
            guard var target = make() else { return nil }
            if !showYear {
                if since, target > today { y -= 1; target = make() ?? target }
                if !since, target < today { y += 1; target = make() ?? target }
            }
            return since ? days(from: target, to: today, calendar: calendar) : days(from: today, to: target, calendar: calendar)
        }

        // MARK: Calendar facts

        // "week of year", "week number of March 9, 2024"
        if let m = lower.wholeMatch(of: /(?:what\s+)?(?:week\s+of\s+(?:the\s+)?year|week\s+number|week\s+no\.?)(?:\s+(?:of|on|for)\s+(.+))?/) {
            var target = today
            if let text = m.1 {
                guard case .date(let y, let mo, let d, _)? = answered(eval(String(text))),
                      let day = calendar.date(from: DateComponents(year: y, month: mo, day: d)) else { return nil }
                target = day
            }
            var iso = Calendar(identifier: .iso8601)
            iso.timeZone = calendar.timeZone
            return .number(value: Double(iso.component(.weekOfYear, from: target)), unit: nil, kind: .plain, fraction: nil)
        }
        // "days in February 2028"
        if let m = lower.wholeMatch(of: /(?:how many\s+)?days\s+in\s+([a-z]+)(?:\s+(\d{4}))?/),
           let month = month(String(m.1)) {
            let year = m.2.flatMap { Int($0) } ?? calendar.component(.year, from: today)
            guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
                  let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
            return .number(value: Double(range.count), unit: "days", kind: .plain, fraction: nil)
        }
        // "weekday on March 9, 2024", "what day is July 4, 2027"
        if let m = lower.wholeMatch(of: /(?:what\s+)?(?:week)?day(?:\s+of\s+(?:the\s+)?week)?\s+(?:is|was|on|of|will be)\s+(.+)/),
           case .date(let y, let mo, let d, _)? = answered(eval(String(m.1))),
           let day = calendar.date(from: DateComponents(year: y, month: mo, day: d)) {
            return .weekday(calendar.component(.weekday, from: day))
        }
        return nil
    }

    /// "21 days", not "21 day", for the calendar's units.
    static func plural(_ r: LineResult?) -> LineResult? {
        guard case .number(let v, let unit?, let kind, let fraction)? = r, v != 1,
              ["day", "week", "month", "year"].contains(unit) else { return r }
        return .number(value: v, unit: unit + "s", kind: kind, fraction: fraction)
    }

    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    static func month(_ word: String) -> Int? {
        let names = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october",
                     "november", "december"]
        guard word.count >= 3 else { return nil }
        return names.firstIndex { $0.hasPrefix(word) || (word == "sept" && $0 == "september") }.map { $0 + 1 }
    }

    static func component(_ word: String) -> Calendar.Component {
        switch word { case "week": .weekOfYear; case "month": .month; case "year": .year; default: .day }
    }

    /// A side of "X to Y" that can be a date: a month's name, a relative day or a numeric date.
    static func looksLikeDate(_ s: String) -> Bool {
        if ["today", "tomorrow", "yesterday", "now"].contains(s) { return true }
        if s.wholeMatch(of: /\d{4}-\d{1,2}-\d{1,2}/) != nil { return true }
        return s.split(whereSeparator: { !$0.isLetter }).contains { month(String($0)) != nil && $0.count >= 3 }
    }

    static func day(_ text: String, eval: (String) -> LineResult?, calendar: Calendar) -> Date? {
        switch eval(text) {
        case .date(let y, let mo, let d, _)?: calendar.date(from: DateComponents(year: y, month: mo, day: d))
        case .dateTime(let y, let mo, let d, _, _, _, _, _, _)?: calendar.date(from: DateComponents(year: y, month: mo, day: d))
        default: nil
        }
    }

    static func days(from a: Date, to b: Date, calendar: Calendar) -> LineResult? {
        guard let n = calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day
        else { return nil }
        return .number(value: Double(n), unit: abs(n) == 1 ? "day" : "days", kind: .plain, fraction: nil)
    }

    static func date(_ d: Date, calendar: Calendar, today: Date) -> LineResult {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return .date(year: c.year!, month: c.month!, day: c.day!,
                     showYear: c.year != calendar.component(.year, from: today))
    }

    /// Rounds a number or money to a step, half away from zero unless up or down is asked.
    static func round(_ r: LineResult?, step: Double, mode: String?) -> LineResult? {
        guard step > 0 else { return nil }
        func f(_ v: Double) -> Double {
            let rule: FloatingPointRoundingRule = mode == "up" ? .up : mode == "down" ? .down : .toNearestOrAwayFromZero
            let q = (v / step).rounded(rule) * step
            return (q / step).rounded() * step == q ? (q * 1e9).rounded() / 1e9 : q
        }
        switch r {
        case .number(let v, let unit, let kind, _)?: return .number(value: f(v), unit: unit, kind: kind, fraction: nil)
        case .money(let v, let code)?: return .money(value: f(v), code: code)
        case .variable(_, let v, let kind, _)?: return .number(value: f(v), unit: nil, kind: kind, fraction: nil)
        case .integer(let v, _)?: return .number(value: f(Double(v)), unit: nil, kind: .plain, fraction: nil)
        default: return nil
        }
    }
}
