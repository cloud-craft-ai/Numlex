# cloud-craft-ai/Numlex

A fork of [Qulierm/Numlex](https://github.com/Qulierm/Numlex) (MIT, see `LICENSE`) for MacBob's launcher calculator,
branch `cloud-craft/core`. Nothing here has been offered upstream yet.

- **NumlexCore stands alone.** A package that depends on it resolves no Sparkle and builds no app; the app and its
  updater are in the manifest only with `NUMLEX_APP=1` (`Scripts/build-app.sh` sets it).
- **Datasets in a `Contents/Resources` bundle.** Swift Build and Xcode make the resource bundle a macOS bundle; the
  locator finds the datasets in either layout.
- **`evaluateQuestion`**: one line answered only when it was read in full (no word stripping), for a launcher.
- **Everyday phrases** (`EverydayPhraseLane`): days between dates, relative days, next/last weekday, week of year, days
  in a month, weekday on a date, rounding phrases, compound units ("5 ft 10 in"), "days in 3 weeks", ingredients
  ("300g butter in cups"), sums across currencies converted, a given rate ("at 1.05 USD/EUR"); in a question also
  "3 million", "3pm in Tokyo" and a glued `m` ("10m × 10m", "2h 35m"). Upstream's own answers are unchanged:
  `swift run NumlexTests` passes all of upstream's cases plus `QuestionCases`.
