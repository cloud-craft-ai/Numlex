import Foundation
import NumlexCore

// Questions: one line asked of a launcher, answered only when the line was read in full (`evaluateQuestion`), plus
// the everyday phrases a launcher is asked (cloud-craft-ai fork). Expected values are facts, never captured output.

private let qRates = Rates(base: "EUR", rates: ["EUR": 1, "USD": 1.08, "GBP": 0.84])
/// Thursday 17 Dec 2026, 10:00 in New York.
private var qCalendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/New_York")!
    return c
}
private let qNow = qCalendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 10))!

private func ask(_ line: String) -> LineResult {
    evaluateQuestion(line, rates: qRates, now: qNow, calendar: qCalendar)
}

private func shown(_ line: String) -> String? {
    AnswerDisplay.text(for: ask(line), decimalPlaces: 2)
}

private func expectShown(_ line: String, _ want: String, file: String = #fileID, line at: Int = #line) throws {
    let got = shown(line)
    guard got == want else {
        throw CaseFailure(message: "[\(line)] expected \(want), got \(got ?? "nothing") (\(ask(line)))", file: file, line: at)
    }
}

private func expectNoAnswer(_ line: String, file: String = #fileID, line at: Int = #line) throws {
    let got = shown(line)
    guard got == nil else {
        throw CaseFailure(message: "[\(line)] must not answer, got \(got!) (\(ask(line)))", file: file, line: at)
    }
}

public var questionCases: [EngineCase] {
    [
        // The 8 confidently wrong answers (gap analysis, 17 Dec 2026): each was a number for part of the line.
        EngineCase("question-never-answers-part-of-the-line") {
            try expectShown("10m × 10m", "100 m²")
            try expectShown("days in 3 weeks", "21 days")
            try expectShown("4 days from now", "Dec 21")
            try expectShown("3 days ago", "Dec 14")
            try expectShown("days since July 15", "155 days")
            try expectShown("days in February 2028", "29 days")
            try expectShown("5.5 rounded down", "5")
            try expectShown("300g butter in cups", "1.32 CUP")
        },
        EngineCase("question-whole-input-rule") {
            for line in ["room 101", "5 apples + 3 apples", "flight 370 to paris", "why is the sky blue",
                         "the 3 of us", "call mom at 5", "2048 game"] {
                try expectNoAnswer(line)
            }
            try expectShown("12 * 3", "36")
            try expectShown("$3k / 5", "$600.00")
            try expectShown("$3m", "$3,000,000.00")
        },
        EngineCase("question-dates-between-and-relative-days") {
            try expectShown("January 10 to February 5", "26 days")
            try expectShown("days between 3 March and 30 May", "88 days")
            try expectShown("days between March 3 and July 19", "138 days")
            try expectShown("days from today to Christmas", "8 days")
            try expectShown("days until March 3", "76 days")
            try expectShown("3 weeks after March 14, 2019", "Apr 4, 2019")
            try expectShown("2 weeks before today", "Dec 3")
            try expectShown("next Thursday", "Dec 24")
            try expectShown("next friday", "Dec 18")
            try expectShown("last monday", "Dec 14")
            try expectShown("1 month from today", "Jan 17, 2027")
        },
        EngineCase("question-calendar-facts") {
            try expectShown("week of year", "51")
            try expectShown("week number of March 9, 2024", "10")
            try expectShown("days in February 2027", "28 days")
            try expectShown("weekday on March 9, 2024", "Saturday")
            try expectShown("what day is July 4, 2027", "Sunday")
        },
        EngineCase("question-time-zones") {
            try expectShown("time in Paris", "4:00 pm")
            try expectShown("now in Tokyo", "12:00 am")
            try expectShown("Tokyo time", "12:00 am")
            try expectShown("3pm in Tokyo", "5:00 am")
            try expectShown("6pm Sydney in Chicago", "1:00 am")
            try expectShown("2am PST to GMT", "10:00 am")
            try expectShown("time difference between Seattle and Moscow", "11 h")
            try expectNoAnswer("3pm in Atlantis")
        },
        EngineCase("question-clocks-and-durations") {
            try expectShown("6:20pm - 2h 35m", "3:45 pm")
            try expectShown("7:30am to 8:45pm", "13 h 15 min")
            try expectShown("1 hour 20 min + 45 min", "2 h 5 min")
        },
        EngineCase("question-compound-units") {
            try expectShown("5 ft 10 in to cm", "177.8 cm")
            try expectShown("5 feet 10 inches in cm", "177.8 cm")
            try expectShown("6 lb 4 oz in kg", "2.83 kg")
            try expectShown("10 m × 10 m", "100 m²")
        },
        EngineCase("question-rounding") {
            try expectShown("1/3 to 2 dp", "0.33")
            try expectShown("37 to nearest 10", "40")
            try expectShown("21 rounded up to nearest 5", "25")
            try expectShown("5.5 rounded up", "6")
            try expectShown("2.5 rounded", "3")
            try expectShown("$12.347 rounded to 2 decimal places", "$12.35")
        },
        EngineCase("question-money") {
            try expectShown("3 million + 10%", "3,300,000")
            try expectShown("2.5 billion / 1000", "2,500,000")
            try expectShown("50 EUR in USD at 1.05 USD/EUR", "$52.50")
            try expectShown("10 USD + 20 EUR in GBP", "£24.58")
            try expectShown("100 usd in eur", "€92.59")
        },
        EngineCase("question-phrases-in-a-sheet") {
            // The phrases are the engine's, so a sheet line answers them too.
            var vars: [String: Double] = [:]
            let lines = evaluateSheet("days in 3 weeks\n5 ft 10 in to cm\nnext friday", variables: &vars, rates: qRates,
                                      decimalPlaces: 2, now: qNow, calendar: qCalendar)
            try expectEqual(lines.map { AnswerDisplay.text(for: $0.result, decimalPlaces: 2) },
                            ["21 days", "177.8 cm", "Dec 18"])
        },
    ]
}
