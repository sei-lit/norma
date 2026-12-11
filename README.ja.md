# norma

[English](README.md) | 日本語

UI のデザインのリンター。プロジェクトのソースを読み、破られているデザインの決まりを、コードのリンターがコードの決まりを報告するのと同じように報告する。

確かめるのは、機械が数か完全一致で決められる決まりだけ。「この余白は 13 だが、スケールにあるのは 12 と 16」「この色はトークンではなく RGB の値から作っている」のようなもの。デザインの見た目が良いかは判断しない。決めるのに人か言語モデルが要る決まりは、ここには置かない。

決まりは 2 つの層に分かれる。

- **Universal**: どのプロジェクトでもデザインを壊すもの。11 pt より小さい文字など。初めから有効で、設定は要らない。
- **Project**: そのプロジェクトのデザインシステム。トークンとスケールの外で、色・余白・角丸・フォントを直接書かない。プロジェクトの設定がトークンを宣言しているときだけ走る。

最初のフロントエンドは、SwiftUI（と UIKit・AppKit）のソースを [SwiftSyntax](https://github.com/swiftlang/swift-syntax) で読む。そのため、報告は式の位置そのものを指し、文字列やコメントの中の数は報告しない。中心の部分（core）は Swift に依存しない。web のフロントエンドと、描画した画面を測る検査がどう収まるかは、[設計](#設計) に書いている。

## 入れ方と走らせ方

Swift 6 のツールチェーン（macOS では Xcode 16 以降）が要る。macOS の Swift 6.2 で試している。macOS だけの API は使っていないので、Linux の Swift 6 でも動くはずだが、まだ走らせていない。

入れずに 1 回だけ走らせるときは、次のようにする。

```sh
git clone https://github.com/sei-lit/norma.git
swift run --package-path norma -c release norma path/to/your/app
```

または、1 回ビルドしてバイナリを `PATH` に置く。

```sh
cd norma
make install                    # builds and copies to ~/.local/bin/norma
norma path/to/your/app
```

`make install PREFIX=/usr/local` なら `/usr/local/bin` に入る。`make uninstall` で消える。`~/.local/bin` が `PATH` に無ければ、`make install` がそう伝える。norma を呼ぶツール（Claude Code のプラグインの [limae](https://github.com/sei-lit/limae) など）は、`PATH` から `norma` を探す。

最初のビルドは SwiftSyntax をコンパイルするので、数分かかる。その後は、ビューが数十個のアプリなら 1 秒よりずっと短く終わる。

## 使い方

```
norma [<project-path>] [--config <file>] [--format text|json]
norma --list-rules | --version | --help
```

- `<project-path>`: プロジェクトのルート（省略するとカレントディレクトリ）。設定と出力のパスは、ここからの相対パス。
- `--config <file>`: 設定のファイル。省略すると、`<project-path>/norma.json` があればそれを使う。設定のファイルが無ければ、universal の決まりだけが走る。
- `--format json`: 機械が読むための出力（[JSON の出力](#json-の出力) を参照）。省略するとテキスト。

終了ステータス:

| ステータス | 意味 |
| --- | --- |
| 0 | error の違反も問題も無い。warning はあってもよい。 |
| 1 | error の違反が 1 つ以上あるか、正しくない抑止のコメントがある。 |
| 2 | 走らなかった。引数の誤り、読めないか正しくない設定、トークンのファイルが無い、など。stdout には何も出さない。 |

テキストの出力はコンパイラと同じ `file:line:column: error: message` の形なので、Xcode やエディタから各行に飛べる。

```
App/Views/CardView.swift:13:18: error: Spacing not on the scale: 12 [spacing-scale]
    allowed: spacing tokens: Theme.Space.s (4), Theme.Space.m (8), Theme.Space.l (16); a number equal to one of them is also fine; always fine: 0
    fix: Use the nearest step: Theme.Space.m (8) or Theme.Space.l (16); if a new step is needed, add it to the token file and the config.
```

## 設定

設定は、確かめるプロジェクトのルートに置く `norma.json` という名前の JSON のファイル。そのプロジェクトのリポジトリに、コードと並べて置く。知らないキー、違う型、知らない名前はエラー（終了ステータス 2）にするので、書き間違いで検査が黙って止まることは無い。

例:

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

### 一番上のキー

| キー | 必須 | 意味 |
| --- | --- | --- |
| `version` | はい | `1` にする。 |
| `include` | いいえ | 確かめるパス。プロジェクトのルートからの相対パス。省略すると `["."]`。 |
| `exclude` | いいえ | 飛ばすパス。隠しディレクトリ（`.build`、`.git`）と `DerivedData`、`Pods`、`Carthage`、`SourcePackages`、`checkouts`、`node_modules` は、いつも飛ばす。 |
| `tokenFiles` | いいえ | トークンを定義するファイル。値を直接書く場所なので、project の決まりはこのファイルを飛ばす。universal の決まりは、このファイルも確かめる。どのファイルも存在していなければならない。 |
| `tokens` | いいえ | project の決まりごとに 1 つの節（下に書く）。project の決まりは、その節があるときだけ走る。 |
| `universal` | いいえ | universal の決まりの設定。`minimumFontSize`（pt。省略すると 11）。 |
| `rules` | いいえ | 決まりの id ごとの severity。`"error"`（省略時）、`"warning"`、`"off"` のどれか（[決まりの強さ](#決まりの強さ) を参照）。`tokens` の節が無い project の決まりを `"error"` か `"warning"` にすると、エラーになる。 |

### `tokens.color`（決まり `no-hardcoded-color`）

| キー | 必須 | 意味 |
| --- | --- | --- |
| `systemColors` | はい | 直接使ってよい名前付きのシステムカラー。`"any"` か、`["white", "systemBackground"]` のようなリスト。`[]` なら、どれも使えない。名前は、SwiftUI・UIKit・AppKit が持つ一覧と照らして確かめる。 |
| `assetColors` | いいえ | 使ってよいアセットカタログの色（`Color("Brand")`）。`"any"`（省略時）か、名前のリスト。 |
| `tokenGroup` | いいえ | 色のトークンがある場所。例: `"Design.Palette"`。メッセージの中でだけ使う。 |

階層のスタイル `primary`、`secondary`、`tertiary`、`quaternary`、`quinary` と、色の `clear` は報告しない。

### `tokens.spacing` と `tokens.radius`（決まり `spacing-scale`、`radius-scale`）

| キー | 必須 | 意味 |
| --- | --- | --- |
| `tokens` | はい | スケール。トークンの名前から pt の値への対応。例: `{ "Design.Space.item": 8 }`。1 つ以上。名前は直し方のヒントに使う。 |
| `literals` | はい | `"on-scale"`: 数をそのまま書いても、トークンの値と同じならよい。`"none"`: 数は書かず、いつもトークンを書く。 |
| `alwaysAllowed` | いいえ | そのまま書いても、いつもよい数。省略すると `[0]`。 |

負の数は絶対値で確かめる（8 があるスケールなら、`-8` もスケールに載っている）。

### `tokens.font`（決まり `no-hardcoded-font`）

| キー | 必須 | 意味 |
| --- | --- | --- |
| `textStyles` | はい | 直接使ってよい Dynamic Type のテキストスタイル（`.font(.body)`）。`"any"`、`["body", "caption"]` のようなリスト、どれも使わないなら `[]`。 |
| `tokenGroup` | いいえ | 文字のスタイルがある場所。例: `"Design.Typeface"`。メッセージの中でだけ使う。 |

## 決まり

| 決まり | 層 | 報告するもの |
| --- | --- | --- |
| `no-hardcoded-color` | project | `Color(red:green:blue:)`、`Color(hue:...)`、`Color(white:)`、数から作る `UIColor(...)`/`NSColor(...)`/`CGColor(...)`、`#colorLiteral`、16 進の値（`Color(hex:)`、`Color("#FF8800")`、`Color(0xFF8800)`）、`systemColors` に無いシステムカラー（`Color.red`、`UIColor.systemRed`、`Color(.systemBackground)`、それと `foregroundColor`、`foregroundStyle`、`tint`、`background`、`fill`、`stroke`、`border`、`shadow(color:)`、グラデーションの `colors:` などに渡した `.red`）、`assetColors` に無いアセットの色。 |
| `spacing-scale` | project | `.padding`、`.safeAreaPadding`、`.contentMargins`、`.offset(x:y:)`、スタックとグリッドと `GridItem` の `spacing:`、`Spacer(minLength:)`、`EdgeInsets(...)` に直接書いた数のうち、スケールが許さないもの。 |
| `radius-scale` | project | `cornerRadius:`（`RoundedRectangle`、`.rect`）、`.cornerRadius(_:)`、`UnevenRoundedRectangle` の半径、`RectangleCornerRadii`、`layer.cornerRadius = ...` に直接書いた数のうち、スケールが許さないもの。 |
| `no-hardcoded-font` | project | `.system(size:)`、`.custom(_:size:)`、`UIFont(name:size:)`、`UIFont.systemFont(ofSize:)` などと、`textStyles` に無いテキストスタイル（`.font(.largeTitle)`、`Font.headline`）。 |
| `min-font-size` | universal | `.system(size:)`、`.custom(_:size:)`、`UIFont`/`NSFont` で決めた文字の大きさのうち、`minimumFontSize`（省略すると 11 pt。Apple の Human Interface Guidelines が iOS で勧める一番小さい大きさ）より小さいもの。設定が無くても有効で、トークンのファイルも確かめる。 |

どの決まりも、省略すると `error`。`norma --list-rules` は、各 id を層と省略時の severity と一緒に出す。

### 決まりの強さ

報告には、それを出した決まりの名前が付く（JSON では `rule`、テキストでは行の最後の `[spacing-scale]`）。severity は、その決まりをこのプロジェクトでどれだけ強く守るかを表す。

| severity | 強さ | 意味 |
| --- | --- | --- |
| `error` | must（必ず守る） | 結果を失敗にする（終了ステータス 1）。 |
| `warning` | should（原則守る） | 報告するが、失敗にはしない。理由があれば外してよい。理由がコードの隣に残るように、[抑止](#1-件の報告を抑止する) として書く。 |
| `off` | — | 確かめない。プロジェクトが自由にしている選択（選んでよい）は決まりではないので、norma が報告することは無い。 |

強さは、プロジェクトが `rules` で決まりごとに選ぶ。norma はコードから強さを決めない。

`a ? b : c` は両方の枝を確かめる。報告は、どれも式の位置そのものに出す。

誤検知をほぼ 0 に保つために、Swift のフロントエンドがわざとしないこと:

- 型の情報を持たないので、`.red` を色として扱うのは、呼び出しから色だと分かる所（上のモディファイア）だけ。`let c: Color = .red` は報告せず、`let c = Color.red` は報告する。
- 計算は確かめない。`Design.Space.card * 2` や `radius / 2` はよい。確かめるのは、そのまま書いた数（負の数や、`CGFloat(...)` で包んだものも含む）だけ。
- 大きさ（`.frame(width:height:)`）は、まだ確かめない。
- 別の所で計算して変数で渡した値は、たどらない。

## 1 件の報告を抑止する

前の行か、同じ行の最後にコメントを置く。決まりの名前と、` -- ` のあとの理由は、どちらも要る。

```swift
// norma-disable-next-line no-hardcoded-color -- brand red from the logo guidelines
Text("New").foregroundStyle(Color(red: 0.86, green: 0.1, blue: 0.2))

Image(systemName: "star").padding(3) // norma-disable-line spacing-scale -- optical alignment with the icon
```

決まりはカンマで区切って複数並べられる。すべての決まりを一度に止める書き方と、ファイル全体に効く書き方は無い（ファイルごと外すには `exclude` を使う）。

- 理由の無い抑止、知らない決まりを挙げた抑止、2 つの形のどちらでもない `norma-` のコメントは、`invalid-suppression` の問題で、severity は error（終了ステータス 1）。
- どの報告にも当たらない抑止は、`unused-suppression` の問題で、severity は warning。
- 抑止した報告は、理由と一緒に JSON の出力に載るので、あとから見直せる。

## JSON の出力

`--format json` はオブジェクトを 1 つ出す。スキーマは [`docs/report.schema.json`](docs/report.schema.json) にあり、出力がスキーマに合っていることをテストで確かめている。スキーマの版 1 の間は、フィールドを足すことはあっても、消したり変えたりはしない。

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

| フィールド | 意味 |
| --- | --- |
| `passed` | 終了ステータスが 1 のとき `false`。 |
| `configFile` | 使った設定。ルートからの相対パス。見つからなかったときは `null`（universal の決まりだけが走る）。 |
| `violations[]` | ファイル、行、列、決まりの順に並べる。`file` はプロジェクトのルートからの相対パス。`line` と `column` は 1 から数える。`column` は `swiftc` と同じく UTF-8 のバイトで数える。 |
| `violations[].found` | 違反したソースの文字列。1 行にまとめる。 |
| `violations[].allowed` | 代わりにプロジェクトが許しているもの。 |
| `violations[].fix` | 1 行の直し方のヒント。使うトークンがあれば、その名前を挙げる。 |
| `problems[].kind` | `invalid-suppression`（error）、`unused-suppression`（warning）、`parse-error`（warning。ファイルは確かめたが、構文エラーの近くの報告が抜けているかもしれない）。 |
| `notEvaluated[]` | 走らなかった決まり。それぞれに `rule`、`layer`、`reason` と、人が読むための `message` がある。`reason` は `no-source-files`（`include` の下にソースのファイルが無く、何も確かめていない）、`no-config`（project の決まりで、設定のファイルが無い）、`no-tokens`（project の決まりで、`tokens` の節が無い）、`turned-off`（`"off"` にしてある）のどれか。0.2.0 で足した。これがあっても、`passed` と終了ステータスは変わらない。 |

norma は推測しない。確かめられなかった決まりは、通ったことにはせず `notEvaluated` に載せる。Swift のファイルが無ければ、`passed` は `true` だが、すべての決まりがそこに載る。ファイルや `tokens` の節が無いときは、テキストの出力も `Not evaluated:` の行で同じことを伝える。

## ほかのツールから呼ぶ

ほかのツール（Claude Code のプラグイン、CI のジョブ、ビルドのスクリプト）は、次のようにする。

1. `norma <project-root> --format json` を走らせ、stdout を読む。
2. 終了ステータス 2 は「走らなかった」として扱い、stderr を見せる。このときは stdout を解析しない。
3. それ以外なら JSON を解析し、`schemaVersion == 1` を確かめる。通ったかどうかは `passed` か終了ステータス（0 か 1）で決める。
4. `notEvaluated` を読む。ここに載った決まりは何も確かめていないので、通ったとは報告せず、`reason` と一緒に評価不可と報告する。`no-source-files` は、何一つ確かめていないということ。
5. `violations` の各項目には、`file`、`line`、`column`、`fix` を使って対応する。`message`、`allowed`、`fix` の文から意味を読み取らない。人が読むための文で、言い回しが変わることがある。何をするかは `rule`、`layer`、`severity` で決める。

`norma --list-rules` は、すべての決まりの id を、層と省略時の severity と一緒に出す。

Xcode では、Run Script の build phase に `norma "$SRCROOT"` を置くと、報告がエディタの行に並んで出る。テキストの出力がコンパイラと同じ形だから。

## 設計

```
Sources/
  NormaCore/    rules, violations, config, suppressions, report. No Swift-syntax code.
  NormaSwift/   the SwiftUI front end: syntax tree -> findings.
  NormaCLI/     arguments, file discovery, output.
  norma/       main.swift
```

フロントエンドは、何かの入力を `Finding` の値に変える。値は、決まりの id、位置、found・allowed・fix の文。残りは core がする。設定から各報告の severity を決め、抑止を当て、レポートを作る。決まりの id は言語ではなくデザインの事実を表す（`swiftui-padding` ではなく `spacing-scale`）。そのため、ほかのフロントエンドも同じ id で報告し、同じ設定のキーが使える。

### web のフロントエンド（あとで）

`NormaWeb` のターゲットを作るなら、CSS（と HTML・JSX のインラインのスタイル）を読み、`color: #ff8800` を `no-hardcoded-color` に、`padding: 13px` を `spacing-scale` に、`border-radius` を `radius-scale` に、`font-size` を `no-hardcoded-font` と `min-font-size` に対応させ、同じ `Finding` の値を返す。CLI はファイルの拡張子でフロントエンドを選ぶ。設定に足すのは、web だけに要るものだけ（たとえば、トークンのグループとしての CSS のカスタムプロパティや、`systemColors` と並べる CSS の名前付きの色）。

### 描画した画面を測る（あとで）

測って確かめる検査の多くは、universal の層に入る。文字と背景のコントラスト比、タップできる領域の大きさ（最小 44 pt）、大きい Dynamic Type の大きさで文字が切れたり重なったりすること、画面の外に出た要素。これらはソースからは読めず、描画した画面が要る。

まだ作っていない計画:

1. 別の手順で各画面を描画し、「測った事実」の JSON のファイルを書く。画面ごと（と、Dynamic Type の大きさとカラースキームごと）に、要素と、その frame、前景と背景の色、文字の大きさ、文字が省略されているか、分かればソースの位置（たとえばアクセシビリティの識別子から）を書く。iOS では、アクセシビリティのツリーをたどってスクリーンショットから色を取る UI テストで作れる。web では Playwright で作れる。
2. `NormaMeasured` のフロントエンドがそのファイルを読み、新しい universal の決まり（`min-contrast`、`min-tap-target`、`text-clipped`、`off-screen`）の `Finding` の値を返す。ファイルの中の数としきい値を比べるだけなので、結果はいつも同じになり、小さい JSON の fixture でテストできる。
3. ソースの行が無い報告のために、`SourceLocation` に画面・要素を指す省略できるフィールドを足す。フィールドを足すだけなので、JSON のスキーマは版 1 のまま。

設定には既にしきい値を置く場所（`universal`）があり、決まりも既に層で分かれている。そのため、今あるものを変えずに、決まりとフロントエンドを足せる。

## 開発

```sh
swift build
swift test
swift run norma Tests/NormaCLITests/Fixtures/sample
```

決まりごとに、その決まりを破るコードと守るコードのテストがある（`Tests/NormaSwiftTests`）。`Tests/NormaCLITests` は、サンプルのプロジェクトで CLI を走らせて JSON を `Fixtures/sample.expected.json` と比べ、出力が `docs/report.schema.json` に合っているかを確かめる。

`docs/ci.yml` は、Linux（`swift:6.2` のコンテナ）でビルドとテストをする GitHub Actions のワークフロー。有効にするには `.github/workflows/ci.yml` にコピーする。ワークフローのファイルを push するには、`workflow` の scope を持つトークンが要る。

意図した変更のあとに、期待するレポートを作り直すときは、次を走らせる。

```sh
swift run norma Tests/NormaCLITests/Fixtures/sample --format json > Tests/NormaCLITests/Fixtures/sample.expected.json
```
