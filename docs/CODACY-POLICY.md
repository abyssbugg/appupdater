# Codacy policy — what Codacy flags and what the repo owns

> **Status (2026-12-25):** the in-repo Codacy configuration is calibrated to the
> repo's documented lint policy. The **external quality gate is not fixed by
> this change**: PR #4's `ACTION_REQUIRED` persists until the owner adjusts the
> gate policy in the Codacy UI (Settings → Gates) or accepts the noise
> consciously. `.codacy.yml` cannot change gate thresholds.

## 1. Policy source of truth

- `.swiftlint.yml` + `docs/RELEASE-PLUMBING.md §3`: style rules are
  **warnings** up to their configured error thresholds (`line_length` >240,
  `cyclomatic_complexity` >50, `function_body_length` >400,
  `type_body_length` >600 are errors); `force_cast` / `force_try` are
  **errors** in shipping code with Tests excluded; `force_unwrapping` is an
  **error** in shipping code and Tests (test-fixture hits are queued for
  root-cause source fixes, not config tricks); style warnings stay visible,
  never hidden.
- The repo's own gate is `swiftlint lint` (0 error-severity hits) plus CI.
  Codacy is a secondary dashboard, not the source of truth for Swift lint.

## 2. What Codacy runs on this repo

- **SwiftLint** (Swift static analysis). Codacy reads `.swiftlint.yml` in
  configuration-file mode — evidence: PR #4 annotations report
  `line_length` at 160 characters and `identifier_name` min length 2, which are
  the repo's `.swiftlint.yml` values, not SwiftLint's defaults (120 / 3).
- **Opengrep** (SAST), **Trivy** (secrets, dependency vulnerabilities via
  `Package.resolved`, malicious packages, license), **PMD CPD** (duplication),
  **Lizard** (complexity).
- Markdown tools (`markdownlint`, `remark-lint`, `AgentLinter`) on docs.
- **Version skew:** Codacy's SwiftLint engine is pinned to **0.63.2**
  (`codacy/codacy-swiftlint` `docs/patterns.json`, as of 2026-12-25), while
  local `swiftlint` is **0.65.1**. SwiftLint 0.63.3 added
  `ignored_literal_argument_functions`
  (defaults include `URL(string:)`, `NSURL(string:)`, `UIImage(named:)`,
  `NSImage(named:)`, `Data(hexString:)`), so local 0.65.1 ignores
  `URL(string: "literal")!` while Codacy 0.63.2 reports it as
  `force_unwrapping`. This is why the local gate shows 0 errors while Codacy
  reports test-fixture `force_unwrapping` hits.

## 3. Config files

- **`.codacy.yml`** — Codacy Cloud configuration. Codacy only reads a
  dot-prefixed file at the repo root (`.codacy.yml` or `.codacy.yaml`); the
  previous `codacy.yml` was not detected (`codacy-analysis
  validate-configuration` reported "No .codacy.yaml or .codacy.yml found").
  Excludes generated/build/workspace output only (`build/**`, `.build/**`,
  `.worktrees/**`, `.swiftpm/**`, `DerivedData/**`). Tests, `Package.resolved`
  and docs stay in scope. Security engines inherit the global exclusions
  above; no security-specific exclusions are configured. It cannot
  enable/disable tools, set pattern severities, or change gate thresholds.
  Because a `.codacy.yml` exists, Codacy UI ignore rules no longer apply (per
  Codacy docs); all ignores must live in this file.
- **`.codacy/codacy.config.json`** — local `@codacy/analysis-cli` config used
  by Verity. Trivy-only; it has **no effect on Codacy Cloud**. Excludes the
  same generated/build/workspace output (`**/build/**`, `**/.build/**`,
  `**/.worktrees/**`, `**/.swiftpm/**`, `**/DerivedData/**`) so Trivy scans
  `Package.resolved` and docs.
- **`.swiftlint.yml`** — SwiftLint rules and thresholds; Codacy reads it in
  configuration-file mode. Codacy assigns its own issue severities and gate
  counts.

## 4. PR #4 findings (2026-12-25)

Codacy's PR #4 summary: **94 new issues — 10 high · 25 medium · 59 minor;
zero critical/security.** Categories: ErrorProne 10 high; Complexity 13 medium
+ 6 minor; BestPractice 12 medium + 8 minor; CodeStyle 42 minor; Documentation
1 minor; Comprehensibility 2 minor. Gate alert (verbatim): **"94 issues
(≤ 0 issues of at least minor severity)"**.

### Intentional test-fixture style (not gate-worthy under repo policy)

- `force_unwrapping` in test URLProtocol stub literals — the audit
  (`docs/competitive-analysis/31-full-project-audit.md §6`) characterizes the
  10 high ErrorProne findings this way. Repo policy tolerates test-fixture
  `force_unwrapping`; test-file hits are queued for source-level fixes, not
  config tricks (`docs/RELEASE-PLUMBING.md §3`).
- `static_over_final_class` in test stubs, short `identifier_name` fixture
  names, and `file_length` / `type_body_length` / `line_length` in test files.
- Style findings are warnings in `.swiftlint.yml` and stay visible, never
  hidden. Tests are intentionally **not** excluded from Codacy's SwiftLint
  engine (see §5).

### Genuine maintainability items (tracked for one cleanup pass, audit §10.4)

- Complexity hot spots: `VersionOracle.resolve` (19), `AppQuit.quitWithOutcome`
  (14), `ManagedUpdater.detect` (14), `MenuData.scheduleLines` (12),
  `GithubSource.pickAsset` (11). Codacy annotations also show
  `Download.swift:212` (26), `HomebrewPackageService.swift:467` (18),
  `SystemUpdateService.swift:97` (14), `CodeSignature.swift:149` (11),
  `HomebrewPackageService.swift:331` (11).
- Parameter counts 6–7 in CLI `runRestore` and `GithubSource.buildInfo`.
- `GithubSource` type body 521 lines; large shipping files:
  `Download.swift` 534, `HomebrewPackageService.swift` 804,
  `CaskResponse.swift` 482, `ScanLocations.swift` 419, `AppQuit.swift` 409.
- `String(decoding:)` → failable-init suggestion in `GithubSource:566`;
  annotations also show `HomebrewPackageService.swift:797-798`,
  `ReleaseNotesService.swift:54`, `ElectronSource.swift:287/297`.
- These are warnings under the repo's policy, not errors; they do not block
  the repo's own gate.

## 5. In-repo vs external Codacy UI

**In-repo (this calibration):**

- `.codacy.yml` renamed from `codacy.yml` (old name was not detected), invalid
  `enabled: true` removed, excludes narrowed to generated/build/workspace
  output (`build/`, `.build/`, `.worktrees/`, `.swiftpm/`, `DerivedData/`).
  Tests, `Package.resolved` and docs stay in scope so Trivy/Opengrep security
  scanning is not hidden outside generated/workspace output.
- `.codacy/codacy.config.json` excludes narrowed to build output so local
  Trivy scans `Package.resolved` and docs.
- No Swift source or test changes.

**External Codacy UI (owner action; cannot be changed from the repo):**

- **Quality gate thresholds:** Repository Settings → Gates. Current gate alert:
  "New issues are over: 0 of at least minor severity" (verbatim: "94 issues
  (≤ 0 issues of at least minor severity)"). `.codacy.yml` cannot change this.
  To stop `ACTION_REQUIRED` on style warnings, the owner must relax the gate
  (raise the threshold or severity floor) or accept the noise.
- **Code patterns page:** tool enable/disable, pattern severities, SwiftLint
  "Configuration file" toggle (verify it is on; evidence suggests it is),
  per-tool ignored paths.
- **UI ignore-rule migration:** because `.codacy.yml` exists, Codacy UI
  ignore rules no longer apply once the file is on the default branch. Check
  the Codacy UI ignore list and port any still-needed paths into
  `.codacy.yml` before relying on the new file.
- If the owner wants Tests excluded from Codacy's SwiftLint engine, that is a
  policy decision for the UI/`.codacy.yml`; this change intentionally does not,
  because `.swiftlint.yml` includes Tests and repo policy keeps style warnings
  visible. Excluding Tests from SwiftLint would hide all test-file SwiftLint
  findings, not just `force_*`.

## 6. Known limitation: per-rule path exclusions

SwiftLint 0.65.1 does not support per-rule path `excluded` keys; the
`excluded: [Tests]` entries under `force_cast` / `force_try` in `.swiftlint.yml`
are not applied by SwiftLint (verified with a temp fixture; `force_unwrapping`
warns "invalid key(s) 'excluded'"). The documented policy "tests excluded from
`force_cast` / `force_try` errors" is therefore enforced by review/source
fixes, not SwiftLint config; the current tree has 0 `force_*` errors. Codacy's `.codacy.yml` cannot
express per-pattern path exclusions either. Fixing `.swiftlint.yml` is out of
scope for this calibration; if the policy needs mechanical enforcement, a
follow-up should either adjust the policy wording or add a lint wrapper.

## 7. Verification

Build, test, lint, and release-artifact checks run on this branch (2026-12-25):

- `swift build` — exit 0.
- `swift test` — 1115 tests / 106 suites passed.
- `swiftlint lint --quiet` — exit 0, 0 error-severity hits (375 style warnings).
- `Scripts/make-app.sh release` — Assembled `build/AppUpdater.app`.
- `codesign -v --strict build/AppUpdater.app` — OK.
- `plutil -lint build/AppUpdater.app/Contents/Info.plist` — OK.
- `python3 -c 'import yaml; yaml.safe_load(open(".codacy.yml"))'` — parses
  (dict with `exclude_paths` and `engines`).
- `codacy-analysis validate-configuration` — "✔ .../.codacy.yml is a valid
  Codacy configuration file".
- `python3 -m json.tool .codacy/codacy.config.json` — parses.
- `git diff --name-only` — no `.swift` files changed.

This is a docs/config-only change; the launch, CLI, and Sparkle verification
lines were not re-run because no runtime code changed.
