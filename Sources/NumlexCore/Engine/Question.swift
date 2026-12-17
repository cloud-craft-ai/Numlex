import Foundation

/// One line asked of a launcher (cloud-craft-ai fork): the line's answer, or `.skip` when the engine did not read the
/// whole line. A sheet may keep a number from part of a line (`room 101`); a question never does.
public func evaluateQuestion(_ line: String, rates: Rates, decimalPlaces: Int = 10, now: Date = Date(),
                             calendar: Calendar = .current, context: NumberFormatContext = .legacy) -> LineResult {
    QuestionMode.$wholeInput.withValue(true) {
        var variables: [String: Double] = [:]
        return evaluateSheet(line, variables: &variables, rates: rates, decimalPlaces: decimalPlaces, now: now,
                             calendar: calendar, context: context).first?.result ?? .skip
    }
}
