#!/bin/bash
# coverage.sh — run the test suite with coverage and print an honest summary.
#
# Usage: Scripts/coverage.sh
#
# Runs `swift test --enable-code-coverage` and extracts line/region/function
# coverage for Sources/ with xcrun llvm-cov. Fails (nonzero) when:
#   - the test run fails or collects zero tests (XCTest discovery trap),
#   - the test binary or merged profdata cannot be found (previous coverage
#     artifacts are removed before the run, so stale data is never reported),
#   - llvm-cov cannot produce a report or no Sources/ files are measured.
#
# BenchmarkHarnessTests is skipped in the coverage run by default: its
# wall-clock thresholds fail under coverage instrumentation + parallel test
# load (observed: version-comparator 3589ms vs 3000ms). The regular
# `swift test` gate still runs it. Override with COVERAGE_SKIP=<regex>
# (COVERAGE_SKIP= runs the full suite).
#
# Outputs (under build/coverage/, gitignored):
#   coverage-test.log      full swift test output
#   coverage-report.txt    per-file llvm-cov report (Sources only)
#   coverage-export.json   llvm-cov export JSON used for the summary
#   coverage-summary.txt   the printed summary
set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "$REPO_ROOT"

mkdir -p "$REPO_ROOT/.build"
LOCK_DIR="$REPO_ROOT/.build/coverage.lock"
if ! mkdir "$LOCK_DIR" 2>/dev/null; then
    echo "FAIL: another coverage run is in progress (remove $LOCK_DIR if stale)" >&2
    exit 1
fi
trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT

OUT_DIR="${COVERAGE_OUT_DIR:-$REPO_ROOT/build/coverage}"
mkdir -p "$OUT_DIR"
LOG="$OUT_DIR/coverage-test.log"
REPORT="$OUT_DIR/coverage-report.txt"
EXPORT_JSON="$OUT_DIR/coverage-export.json"
SUMMARY="$OUT_DIR/coverage-summary.txt"
rm -f "$LOG" "$REPORT" "$EXPORT_JSON" "$SUMMARY"

command -v xcrun >/dev/null 2>&1 || {
    echo "FAIL: xcrun not found — Xcode command line tools are required" >&2
    exit 1
}
xcrun --find llvm-cov >/dev/null 2>&1 || {
    echo "FAIL: xcrun llvm-cov not available in the active toolchain" >&2
    exit 1
}
command -v python3 >/dev/null 2>&1 || {
    echo "FAIL: python3 not found (needed to summarize llvm-cov export)" >&2
    exit 1
}

BIN_PATH="$(swift build --show-bin-path)"
CODECOV_JSON="$(swift test --show-codecov-path 2>/dev/null | tail -1 || true)"
if [ -z "$CODECOV_JSON" ]; then
    CODECOV_JSON="$(swift test --show-codecov-path 2>&1 >/dev/null | tail -1 || true)"
fi
case "$CODECOV_JSON" in
    /*/codecov/*.json) CODECOV_DIR="$(dirname "$CODECOV_JSON")" ;;
    *) CODECOV_DIR="$BIN_PATH/codecov" ;;
esac
PROFDATA="$CODECOV_DIR/default.profdata"

# Never report stale coverage: remove previous artifacts before the run.
if [ -n "$CODECOV_DIR" ] && [ -d "$CODECOV_DIR" ]; then
    rm -f "$PROFDATA" "$CODECOV_DIR"/*.profraw "$CODECOV_DIR"/*.json
fi

SKIP_REGEX="${COVERAGE_SKIP-BenchmarkHarnessTests}"
TEST_ARGS=(--enable-code-coverage)
if [ -n "$SKIP_REGEX" ]; then
    echo "== coverage: swift test --enable-code-coverage --skip $SKIP_REGEX =="
    echo "   (BenchmarkHarnessTests wall-clock thresholds are not meaningful under coverage"
    echo "    instrumentation; the regular swift test gate still runs them)"
    TEST_ARGS+=(--skip "$SKIP_REGEX")
else
    echo "== coverage: swift test --enable-code-coverage (full suite) =="
fi

set +e
swift test "${TEST_ARGS[@]}" 2>&1 | tee "$LOG"
TEST_STATUS=${PIPESTATUS[0]}
set -e
if [ "$TEST_STATUS" -ne 0 ]; then
    echo "FAIL: coverage test run failed (exit $TEST_STATUS) — no coverage summary reported" >&2
    exit "$TEST_STATUS"
fi
grep -qE "Test run with [1-9][0-9]* tests" "$LOG" || {
    echo "FAIL: test count line missing or zero (XCTest discovery trap)" >&2
    exit 1
}
grep "Test run with" "$LOG" | tail -1

TEST_BINARY="$BIN_PATH/AppUpdaterCoreTests.xctest/Contents/MacOS/AppUpdaterCoreTests"
if [ ! -x "$TEST_BINARY" ]; then
    TEST_BINARY="$(find "$BIN_PATH" -type f -path '*AppUpdaterCoreTests.xctest*' -name AppUpdaterCoreTests 2>/dev/null | head -1)"
fi

if [ ! -s "$PROFDATA" ]; then
    FOUND_PROFDATA="$(find "$BIN_PATH" -type f -name default.profdata 2>/dev/null | head -1)"
    if [ -n "$FOUND_PROFDATA" ]; then
        PROFDATA="$FOUND_PROFDATA"
        CODECOV_DIR="$(dirname "$PROFDATA")"
    fi
fi
[ -s "$PROFDATA" ] || {
    echo "FAIL: merged coverage profile missing (expected $PROFDATA) — coverage data was not produced" >&2
    exit 1
}
[ -x "$TEST_BINARY" ] || {
    echo "FAIL: test binary not found under $BIN_PATH — cannot map coverage to Sources" >&2
    exit 1
}

echo "== coverage: llvm-cov report =="
xcrun llvm-cov report "$TEST_BINARY" \
    -instr-profile="$PROFDATA" \
    -ignore-filename-regex='/(Tests|\.build)/' \
    > "$REPORT" || {
    echo "FAIL: llvm-cov report failed — coverage data could not be read" >&2
    exit 1
}
grep -q '^TOTAL' "$REPORT" || {
    echo "FAIL: llvm-cov report has no TOTAL row" >&2
    exit 1
}

xcrun llvm-cov export "$TEST_BINARY" \
    -instr-profile="$PROFDATA" \
    -summary-only \
    > "$EXPORT_JSON" || {
    echo "FAIL: llvm-cov export failed" >&2
    exit 1
}

python3 - "$EXPORT_JSON" "$SUMMARY" "$SKIP_REGEX" "$REPO_ROOT" <<'PYEOF'
import json
import sys

export_path, summary_path, skip_regex, repo_root = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
with open(export_path, encoding="utf-8") as fh:
    data = json.load(fh)
files = data["data"][0]["files"]

metrics = ("lines", "regions", "functions")
overall = {m: [0, 0] for m in metrics}
groups = {}
targets = set()

sources_root = repo_root.rstrip("/") + "/Sources/"
for entry in files:
    name = entry["filename"]
    if not name.startswith(sources_root):
        continue
    rel = name[len(sources_root):]
    parts = rel.split("/")
    target = parts[0]
    targets.add(target)
    group = parts[1] if len(parts) > 2 else "(root)"
    key = f"{target}/{group}"
    bucket = groups.setdefault(key, {m: [0, 0] for m in metrics})
    summary = entry["summary"]
    for m in metrics:
        count = summary[m]["count"]
        covered = summary[m]["covered"]
        bucket[m][0] += covered
        bucket[m][1] += count
        overall[m][0] += covered
        overall[m][1] += count

if overall["lines"][1] == 0:
    sys.stderr.write("FAIL: no Sources/ files found in coverage export\n")
    sys.exit(1)

def pct(covered, count):
    return (100.0 * covered / count) if count else 0.0

lines = []
lines.append("Coverage summary (Sources only; Tests and .build excluded)")
lines.append("")
lines.append(
    "Overall: lines {:.2f}% ({}/{}), regions {:.2f}% ({}/{}), functions {:.2f}% ({}/{})".format(
        pct(*overall["lines"]), overall["lines"][0], overall["lines"][1],
        pct(*overall["regions"]), overall["regions"][0], overall["regions"][1],
        pct(*overall["functions"]), overall["functions"][0], overall["functions"][1],
    )
)
lines.append("")
lines.append("Per source directory:")
lines.append("  {:<32} {:>9} {:>9} {:>9}".format("Directory", "Lines", "Regions", "Functions"))
for key in sorted(groups):
    bucket = groups[key]
    lines.append("  {:<32} {:>8.2f}% {:>8.2f}% {:>8.2f}%".format(
        key,
        pct(*bucket["lines"]),
        pct(*bucket["regions"]),
        pct(*bucket["functions"]),
    ))
lines.append("")
lines.append("Measured targets: " + ", ".join(sorted(targets)))
lines.append("Not measured: AppUpdaterApp, appupdater-cli, AppUpdaterHelper (no test target links them)")
if skip_regex:
    lines.append("")
    lines.append(f"Note: tests matching '{skip_regex}' were skipped in this coverage run.")
    if skip_regex == "BenchmarkHarnessTests":
        lines.append("      (wall-clock benchmark thresholds fail under coverage instrumentation; the regular swift test gate runs them)")

text = "\n".join(lines) + "\n"
with open(summary_path, "w", encoding="utf-8") as fh:
    fh.write(text)
sys.stdout.write(text)
PYEOF

echo "Coverage artifacts:"
echo "  $REPORT"
echo "  $SUMMARY"
echo "  $EXPORT_JSON"
echo "  $LOG"
