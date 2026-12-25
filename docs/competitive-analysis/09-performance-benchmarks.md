# 09 — Performance Benchmarks (Phase 8)

**Scope:** Measured performance of AppUpdater in this environment; available competitor timing evidence; what could not be measured.
**Evidence:** E-001, E-006, E-012, E-020, E-022, E-028
**Constraint:** No live UI launch of Updatest/MacUpdater was possible (Accessibility permission denied, E-021). Competitor launch time, memory, CPU, and network check duration are UNMEASURED. No installs/downloads were run.

## 1. Environment

- macOS 27.4 (26D5036g), Apple M1, 16 GB RAM, MacBookPro17,1 (E-001).
- Swift 6.4.4, Xcode 27.3 (27C47), Homebrew 7.0.22, swiftlint installed.
- Repo HEAD `2bb02f9`, clean worktree; 28,753 lines Sources, 22,772 lines Tests, 60 test files; Sparkle 2.10.1 only dependency; `build/` absent (E-011, E-033).

## 2. AppUpdater measurements

| Benchmark | Result | Conditions | Evidence |
|---|---|---|---|
| `swift test` | **920 tests in 80 suites passed, 61.3 s** | Debug build, this machine, single run | E-028 |
| `swift run appupdater-cli scan` | 65 apps inventoried | Default /Applications + custom locations (none configured) | E-012 |
| `swift run appupdater-cli check` (65 apps) | **69.17 s** | Network stalled on GitHub Pages/formulae.brew.sh (TCP SYN_SENT) | E-020 |
| `check --apps` (5 apps) | **65.3 s** | Same stall; latency dominated by cask index revalidation | E-020 |
| `check` verdicts | 45 current, 19 unknown, 1 update (Parallels false positive) | Same run | E-012, E-039 |
| Cask index cache | `~/Library/Application Support/AppUpdater/cask.json` present | — | E-012 |
| Network stall | `lsof` TCP SYN_SENT to 185.199.109–111.153:443 | GitHub Pages / formulae.brew.sh | E-020 |
| Source timeouts | CaskIndexStore 15 s connect / 300 s resource; Sparkle default 60 s; no overall timeout | Source review | E-019 |

**Interpretation:** The 65–69 s check time is **not** a fair steady-state benchmark: it reflects a network stall in this environment plus lack of an overall timeout. Even so, it exposes a real reliability issue — a single slow host can hold the entire check for up to 300 s because `checkAll` awaits all tasks in an unbounded TaskGroup. A healthy-network baseline should be re-measured after adding per-source and overall timeouts.

## 3. Competitor timing evidence

| Product | Measurement | Source | Confidence |
|---|---|---|---|
| MacUpdater 3.5.0 | "finished scanning 70 apps in 11 seconds" and 44 seconds (two log entries) | `MacUpdater.log` (E-006) | VERIFIED (log text); scan only, not network check |
| Updatest 3.1.3 | `launch_snapshot.json` contains 68 applications, 205 formulae, system updates | E-022 | VERIFIED (data present); timing UNKNOWN |
| Updatest 3.1.3 | `brew_api_cache.json` ~20 MB + ETag; `Cache.db` metadata cache | E-005, E-024 | VERIFIED (files); cache hit rate UNKNOWN |
| Updatest 3.1.3 | Launch time, memory, CPU, check duration | — | UNMEASURED (Accessibility blocked) |
| MacUpdater 3.5.0 | Launch time, memory, CPU, check duration | — | UNMEASURED |

## 4. What was not measured

- Cold/warm launch time for all three apps.
- Resident memory and CPU during idle, scan, check, and install.
- Network request counts, bytes transferred, and cache hit rates.
- Disk I/O during scan/backup/install.
- Install duration and rollback duration.
- Battery impact.
- UI responsiveness/frame rate.

All are marked UNTESTED in `benchmark-results.csv`.

## 5. Recommendations

1. Add per-source timeouts (connect + total) and an overall check deadline with cancellation; surface partial results with per-source status.
2. Apply proxy configuration to all sources (Sparkle/Electron currently bypass).
3. Cache cask index with conditional GET and a short revalidation window; avoid blocking checks on index refresh.
4. Add a benchmark harness (CLI `--benchmark` or XCTest measure) for scan, check (warm/cold), and install plan; record on CI.
5. Re-run the 65-app check on a healthy network to establish a true baseline.
6. Measure competitor launch/memory via `ps`/Instruments once Accessibility or manual observation is available (read-only, no installs).

## 6. Confidence and unknowns

- VERIFIED: all AppUpdater numbers above (tool output).
- VERIFIED: MacUpdater log scan timings.
- UNMEASURED: competitor runtime performance; healthy-network AppUpdater check time; install timings.
