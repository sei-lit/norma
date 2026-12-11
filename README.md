# norma

The name is Latin: a *norma* was a carpenter's square, and from it the word came to mean a
standard. The tool used to be called design-lint.

A linter for UI design. It reads a project's source and reports design rules that are broken,
the way a code linter reports code rules.

It only checks rules a machine can decide with a number or an exact match: "this padding is 13,
the scale has 12 and 16", "this color is built from RGB values instead of a token". It does not
judge whether a design looks good. If deciding a rule needs a person or a language model, the
rule does not belong here.

Rules come in two layers:

- **Universal**: things that break a design in any project, such as text smaller than 11 pt.
  These are on by default and need no config.
- **Project**: a project's own design system: no hard-coded colors, spacing, radii or fonts
  outside its tokens and scales. These run only when the project's config declares the tokens.

The first front end reads SwiftUI (and UIKit/AppKit) source with
[SwiftSyntax](https://github.com/swiftlang/swift-syntax), so findings point at the exact
expression and a number inside a string or comment is never reported. The core does not depend
on Swift; see [Design](#design) for how a web front end and measured-screen checks fit in.

## Install and run

You need a Swift 6 toolchain (Xcode 16 or later on macOS). It is tested with Swift 6.2 on macOS. It uses no macOS-only API, so Swift 6 on Linux should work too, but that has not been run yet.

Run it once without installing:

```sh
git clone https://github.com/sei-lit/norma.git
swift run --package-path norma -c release norma path/to/your/app
```

Or build once and put the binary on your `PATH`:

```sh
cd norma
make install                    # builds and copies to ~/.local/bin/norma
norma path/to/your/app
```

`make install PREFIX=/usr/local` installs to `/usr/local/bin` instead, and `make uninstall`
removes it. If `~/.local/bin` is not on your `PATH`, `make install` says so. Tools that call
norma (such as the [limae](https://github.com/sei-lit/limae) Claude Code plugin) look for `norma` on `PATH`.

The first build takes a few minutes because it compiles SwiftSyntax. Later runs take well under
a second for an app with a few dozen views.

## Usage

```
norma [<project-path>] [--config <file>] [--format text|json]
norma --list-rules | --version | --help
```

- `<project-path>`: the project root (default: current directory). Paths in the config and in
  the output are relative to it.
- `--config <file>`: config file. Default: `<project-path>/norma.json` if it exists.
  Without a config file, only universal rules run.
- `--format json`: machine-readable output (see [JSON output](#json-output)). The default is
  text.

Exit status:

| Status | Meaning |
| --- | --- |
| 0 | No error-severity violations or problems. Warnings may be present. |
| 1 | At least one error-severity violation, or an invalid suppression comment. |
| 2 | Could not run: bad arguments, unreadable or invalid config, missing token file. Nothing is printed on stdout. |

Text output uses the compiler's `file:line:column: error: message` form, so Xcode and editors
can jump to each line:

```
App/Views/CardView.swift:13:18: error: Spacing not on the scale: 12 [spacing-scale]
    allowed: spacing tokens: Theme.Space.s (4), Theme.Space.m (8), Theme.Space.l (16); a number equal to one of them is also fine; always fine: 0
    fix: Use the nearest step: Theme.Space.m (8) or Theme.Space.l (16); if a new step is needed, add it to the token file and the config.
```

## Config

The config is a JSON file named `norma.json` at the root of the project that is checked.
It lives in that project's repository, next to its code. Unknown keys, wrong types and unknown
names are errors (exit 2), so a typo never silently turns a check off.

Example:

```json
{
  "version": 1,
  "include": ["App"],
  "exclude": ["App/UITests"],
  "tokenFiles": ["App/Shared/Design.swift"],
  "tokens": {
    "color": {
      "tokenGroup": "Design.Palette",
      "systemColors": ["white"]
    },
    "spacing": {
      "tokens": { "Design.Space.item": 8, "Design.Space.group": 12, "Design.Space.card": 16 },
      "literals": "none",
      "alwaysAllowed": [0]
    },
    "radius": {
      "tokens": { "Design.Radius.media": 12, "Design.Radius.card": 24 },
      "literals": "none"
    },
    "font": {
      "tokenGroup": "Design.Typeface",
      "textStyles": []
    }
  },
  "universal": { "minimumFontSize": 11 },
  "rules": { "radius-scale": "warning" }
}
```

### Top-level keys

| Key | Required | Meaning |
| --- | --- | --- |
| `version` | yes | Must be `1`. |
| `include` | no | Paths to check, relative to the project root. Default `["."]`. |
| `exclude` | no | Paths to skip. Hidden directories (`.build`, `.git`) and `DerivedData`, `Pods`, `Carthage`, `SourcePackages`, `checkouts`, `node_modules` are always skipped. |
| `tokenFiles` | no | Files that define the tokens. Project rules skip them, because literal values belong there. Universal rules still check them. Each file must exist. |
| `tokens` | no | One section per project rule (below). A project rule runs only when its section is present. |
| `universal` | no | Options for universal rules: `minimumFontSize` (points, default 11). |
| `rules` | no | Severity per rule id: `"error"` (default), `"warning"` or `"off"` (see [Rule strength](#rule-strength)). Setting a project rule to `"error"` or `"warning"` without its `tokens` section is an error. |

### `tokens.color` (rule `no-hardcoded-color`)

| Key | Required | Meaning |
| --- | --- | --- |
| `systemColors` | yes | Which named system colors may be used directly: `"any"`, or a list such as `["white", "systemBackground"]`. `[]` allows none. Names are checked against the list SwiftUI, UIKit and AppKit provide. |
| `assetColors` | no | Which asset catalog colors (`Color("Brand")`) may be used: `"any"` (default) or a list of names. |
| `tokenGroup` | no | Where the color tokens live, e.g. `"Design.Palette"`. Used only in messages. |

The hierarchical styles `primary`, `secondary`, `tertiary`, `quaternary`, `quinary` and the
color `clear` are never reported.

### `tokens.spacing` and `tokens.radius` (rules `spacing-scale`, `radius-scale`)

| Key | Required | Meaning |
| --- | --- | --- |
| `tokens` | yes | The scale: token name to value in points, e.g. `{ "Design.Space.item": 8 }`. At least one. Names are used in fix hints. |
| `literals` | yes | `"on-scale"`: a bare number is fine when it equals a token's value. `"none"`: write the token, never the number. |
| `alwaysAllowed` | no | Numbers that are always fine as literals. Default `[0]`. |

A negative number is checked by its absolute value (`-8` is on a scale that has 8).

### `tokens.font` (rule `no-hardcoded-font`)

| Key | Required | Meaning |
| --- | --- | --- |
| `textStyles` | yes | Which Dynamic Type text styles may be used directly (`.font(.body)`): `"any"`, a list such as `["body", "caption"]`, or `[]` for none. |
| `tokenGroup` | no | Where the type styles live, e.g. `"Design.Typeface"`. Used only in messages. |

## Rules

| Rule | Layer | Reports |
| --- | --- | --- |
| `no-hardcoded-color` | project | `Color(red:green:blue:)`, `Color(hue:...)`, `Color(white:)`, `UIColor(...)`/`NSColor(...)`/`CGColor(...)` built from numbers, `#colorLiteral`, hex values (`Color(hex:)`, `Color("#FF8800")`, `Color(0xFF8800)`), system colors not in `systemColors` (`Color.red`, `UIColor.systemRed`, `Color(.systemBackground)`, and `.red` passed to `foregroundColor`, `foregroundStyle`, `tint`, `background`, `fill`, `stroke`, `border`, `shadow(color:)`, gradients' `colors:` and similar), asset colors not in `assetColors`. |
| `spacing-scale` | project | Number literals in `.padding`, `.safeAreaPadding`, `.contentMargins`, `.offset(x:y:)`, `spacing:` of stacks, grids and `GridItem`, `Spacer(minLength:)`, and `EdgeInsets(...)` that are not allowed by the scale. |
| `radius-scale` | project | Number literals in `cornerRadius:` (`RoundedRectangle`, `.rect`), `.cornerRadius(_:)`, `UnevenRoundedRectangle` radii, `RectangleCornerRadii`, and `layer.cornerRadius = ...` that are not allowed by the scale. |
| `no-hardcoded-font` | project | `.system(size:)`, `.custom(_:size:)`, `UIFont(name:size:)`, `UIFont.systemFont(ofSize:)` and the like, and text styles not in `textStyles` (`.font(.largeTitle)`, `Font.headline`). |
| `min-font-size` | universal | Fixed font sizes below `minimumFontSize` (11 pt by default, the smallest size Apple's Human Interface Guidelines recommend on iOS) in `.system(size:)`, `.custom(_:size:)`, `UIFont`/`NSFont`. On without a config, and also checks token files. |

Every rule is `error` by default. `norma --list-rules` prints each id with its layer and
default severity.

### Rule strength

Each finding names the rule that produced it (`rule` in JSON, `[spacing-scale]` at the end of a
text line), and its severity says how strongly the rule binds in this project:

| Severity | Strength | Meaning |
| --- | --- | --- |
| `error` | must (必ず守る) | Fails the run (exit 1). |
| `warning` | should (原則守る) | Reported, does not fail the run. An exception is fine when there is a reason; write it as a [suppression](#suppressing-one-finding) so the reason stays next to the code. |
| `off` | — | Not checked. A choice the project leaves free (選んでよい) is not a rule, so norma has nothing to report for it. |

The project picks the strength per rule in `rules`. norma never decides it from the code.

Both branches of `a ? b : c` are checked. Each finding is reported at the exact expression.

What the Swift front end does not do, on purpose, to keep false positives near zero:

- It has no type information, so `.red` is treated as a color only where the call makes that
  clear (the modifiers above). `let c: Color = .red` is not reported; `let c = Color.red` is.
- Arithmetic is not checked: `Design.Space.card * 2` and `radius / 2` are fine. Only a bare
  number (optionally negative, or wrapped in `CGFloat(...)`) is.
- Sizes (`.frame(width:height:)`) are not checked yet.
- Values computed elsewhere and passed in through variables are not followed.

## Suppressing one finding

Put a comment on the line before, or at the end of the same line. Naming the rule and giving a
reason after ` -- ` are both required:

```swift
// norma-disable-next-line no-hardcoded-color -- brand red from the logo guidelines
Text("New").foregroundStyle(Color(red: 0.86, green: 0.1, blue: 0.2))

Image(systemName: "star").padding(3) // norma-disable-line spacing-scale -- optical alignment with the icon
```

Several rules can be listed, separated by commas. There is no way to switch off all rules at
once, and no file-wide form (use `exclude` for whole files).

- A suppression without a reason, with an unknown rule, or a `norma-` comment that is not
  one of the two forms is an `invalid-suppression` problem at error severity (exit 1).
- A suppression that matches nothing is an `unused-suppression` problem at warning severity.
- Suppressed findings are listed in the JSON output with their reasons, so they can be audited.

## JSON output

`--format json` prints one object. The schema is in
[`docs/report.schema.json`](docs/report.schema.json) and a test keeps it in step with the output.
Within schema version 1, fields may be added but not removed or changed.

```json
{
  "schemaVersion": 1,
  "tool": { "name": "norma", "version": "0.2.0" },
  "configFile": "norma.json",
  "passed": false,
  "summary": {
    "filesChecked": 3,
    "errors": 5,
    "warnings": 2,
    "suppressed": 2,
    "problems": 2,
    "byRule": { "spacing-scale": 1, "no-hardcoded-font": 2 }
  },
  "violations": [
    {
      "rule": "spacing-scale",
      "layer": "project",
      "severity": "error",
      "file": "App/Views/CardView.swift",
      "line": 13,
      "column": 18,
      "message": "Spacing not on the scale",
      "found": "12",
      "allowed": "spacing tokens: Theme.Space.s (4), Theme.Space.m (8), Theme.Space.l (16); ...",
      "fix": "Use the nearest step: Theme.Space.m (8) or Theme.Space.l (16); ..."
    }
  ],
  "suppressed": [
    { "violation": { "rule": "no-hardcoded-color", "...": "..." }, "reason": "brand red from the logo guidelines" }
  ],
  "problems": [
    {
      "kind": "invalid-suppression",
      "severity": "error",
      "file": "App/Views/Suppressed.swift",
      "line": 8,
      "column": 13,
      "message": "Add a reason after \" -- \", ..."
    }
  ],
  "notEvaluated": []
}
```

| Field | Meaning |
| --- | --- |
| `passed` | `false` when exit status is 1. |
| `configFile` | Config used, relative to the root; `null` when none was found (universal rules only). |
| `violations[]` | Sorted by file, line, column, rule. `file` is relative to the project root. `line` and `column` are 1-based; `column` counts UTF-8 bytes, as `swiftc` does. |
| `violations[].found` | The offending source text, on one line. |
| `violations[].allowed` | What the project allows instead. |
| `violations[].fix` | A one-line fix hint, naming the token to use when there is one. |
| `problems[].kind` | `invalid-suppression` (error), `unused-suppression` (warning), `parse-error` (warning: the file was still checked, but findings near the syntax error may be missing). |
| `notEvaluated[]` | Rules that did not run, each with `rule`, `layer`, `reason` and a `message` for people. `reason` is `no-source-files` (no source file under `include`, so nothing was checked), `no-config` (a project rule and no config file), `no-tokens` (a project rule whose `tokens` section is missing) or `turned-off` (set to `"off"`). Added in 0.2.0; `passed` and the exit status do not change. |

norma does not guess. A rule it could not check is listed in `notEvaluated` instead of
counting as passed: with no Swift files, `passed` is `true` but every rule is listed there.
The text output says the same in a `Not evaluated:` line when files or a `tokens` section are
missing.

## Calling it from another tool

Another tool (a Claude Code plugin, a CI job, a build script) should:

1. Run `norma <project-root> --format json` and read stdout.
2. Treat exit status 2 as "could not run" and show stderr. Do not parse stdout in that case.
3. Otherwise parse the JSON, check `schemaVersion == 1`, and use `passed` or the exit status
   (0/1) for pass/fail.
4. Read `notEvaluated`. A rule listed there checked nothing, so report it as "not evaluated"
   with its `reason`, not as passed. `no-source-files` means nothing at all was checked.
5. For each item in `violations`, act on `file`, `line`, `column`, `fix`. Do not parse
   `message`, `allowed` or `fix` for meaning; they are for people and may be reworded.
   Use `rule`, `layer` and `severity` to decide what to do.

`norma --list-rules` prints every rule id with its layer and default severity.

In Xcode, a Run Script build phase with `norma "$SRCROOT"` shows findings inline, because
the text output uses the compiler's format.

## Design

```
Sources/
  NormaCore/    rules, violations, config, suppressions, report. No Swift-syntax code.
  NormaSwift/   the SwiftUI front end: syntax tree -> findings.
  NormaCLI/     arguments, file discovery, output.
  norma/       main.swift
```

A front end turns some input into `Finding` values: a rule id, a location, and the found /
allowed / fix text. The core does the rest: it gives each finding its severity from the config,
applies suppressions, and builds the report. Rule ids describe the design fact, not the
language (`spacing-scale`, not `swiftui-padding`), so other front ends report under the same
ids and the same config keys apply.

### Web front end (later)

A `NormaWeb` target would read CSS (and inline styles in HTML/JSX), map `color: #ff8800`
to `no-hardcoded-color`, `padding: 13px` to `spacing-scale`, `border-radius` to
`radius-scale`, `font-size` to `no-hardcoded-font` / `min-font-size`, and return the same
`Finding` values. The CLI would pick the front end by file extension. Config would gain only
what is web-specific (for example CSS custom properties as the token group, and CSS named
colors next to `systemColors`).

### Measured screens (later)

The universal layer is where most measured checks belong: text/background contrast ratio,
tap target size (44 pt minimum), text clipped or overlapping at large Dynamic Type sizes,
elements off-screen. These cannot be read from source; they need a rendered screen.

The plan, without building it yet:

1. A separate step renders each screen and writes a "measured facts" JSON file: for each screen
   (and Dynamic Type size and color scheme), the elements with their frame, foreground and
   background colors, font size, whether text is truncated, and the source location when known
   (for example from accessibility identifiers). On iOS this can come from a UI test that walks
   the accessibility tree and samples a screenshot; on the web, from Playwright.
2. A `NormaMeasured` front end reads that file and returns `Finding` values for new
   universal rules (`min-contrast`, `min-tap-target`, `text-clipped`, `off-screen`). It only
   compares numbers in the file against thresholds, so it stays deterministic and testable
   with small JSON fixtures.
3. `SourceLocation` gains an optional screen/element reference for findings that have no
   source line. That is an added field, so the JSON schema stays at version 1.

The config already has the place for thresholds (`universal`), and rules are already split by
layer, so this adds rules and a front end without changing the existing ones.

## Development

```sh
swift build
swift test
swift run norma Tests/NormaCLITests/Fixtures/sample
```

Each rule has tests with code that breaks it and code that follows it
(`Tests/NormaSwiftTests`). `Tests/NormaCLITests` runs the CLI on a sample project and
compares the JSON with `Fixtures/sample.expected.json`, and checks the output against
`docs/report.schema.json`.

`docs/ci.yml` is a GitHub Actions workflow that builds and tests on Linux (`swift:6.2`
container). To turn it on, copy it to `.github/workflows/ci.yml`; pushing workflow files needs a
token with the `workflow` scope.

To regenerate the expected report after an intended change:

```sh
swift run norma Tests/NormaCLITests/Fixtures/sample --format json > Tests/NormaCLITests/Fixtures/sample.expected.json
```
