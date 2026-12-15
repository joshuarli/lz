Prefix: LZP
Next: 6

# Open work
### LZP-1 · P3 · Measure complete pager journeys and resource growth

- **Area:** bench
- **Where:** benches/bench.rs; docs/benchmarks.md
- **Problem:** The synthetic library benchmarks do not verify completed interactive or redirected pager work, startup, memory growth, or long-line and stream behavior; regressions in those outcomes can be missed.
- **Recommendation:** Add representative end-to-end workloads with output or terminal oracles and scoped resource measurements.
- **Fix with:** refactor-benchmarks
- **Effort:** L

### LZP-2 · P3 · Establish valid comparative performance gates and attribution

- **Area:** bench
- **Where:** benches/baseline.json; benches/driver.py; Makefile
- **Problem:** The baseline has synthetic results without interleaved reference comparisons or budgets; CPU, memory, I/O and trace attribution for pager journeys is incomplete, so a regression can go undetected.
- **Recommendation:** Define matched reference budgets and host-valid interleaved runs, then document low-overhead profiling and syscall attribution for each journey.
- **Fix with:** bench-pyramid
- **Effort:** L

### LZP-3 · P3 · Verify benchmark cleanup and input identity

- **Area:** bench
- **Where:** benches/bench.rs; benches/driver.py
- **Problem:** Fixture cleanup is best effort and runs do not verify leftover processes or record complete artifact and host identity; stale state can obscure a regression.
- **Recommendation:** Verify cleanup and capture the minimum artifact, source and host identity needed to reproduce a run.
- **Fix with:** bench-pyramid
- **Effort:** M

### LZP-4 · P3 · CLI version output omits the owned maintainer footer

- **Area:** Owned-tool CLI
- **Where:** `src/main.rs`; `src/cli_help.rs`; `tests/cli_help.rs`; `a3c03d15e7c7`; https://github.com/joshuarli/usr/blob/d90ae42ca55055ff4a665b861168ac77ee87feb9/dotfiles/base/.agents/standards/design-cli.md#owned-tools
- **Problem:** The provenance-verified macOS installation returned success for `less --version` with stdout on a pseudoterminal. Its version response lacked the exact owned maintainer line. The redirected response also had no footer. Terminal version output is a support discovery path.
- **Recommendation:** Implement both `--version` and the `version` subcommand. Show the same maintainer footer once in both terminal responses. Preserve the existing redirected and structured version formats. Keep `-v` as an alias only where it already means version, and preserve verbose or other meanings elsewhere. Test both required forms on a PTY and under capture.
- **Fix with:** none
- **Effort:** S

### LZP-5 · P3 · Admit or retire four parked parity probe cases

- **Area:** parity
- **Where:** `tests/parity/cases.json`; branches `parity/s04ah-negative`, `parity/s04ai-large-raw`, `parity/s08h-nonboundary`, `parity/s11l-suspend`
- **Problem:** Four parity cases from the November parity campaign exist only on those branches: `invocation-line-number-width-negative`, `invocation-tab-large-raw`, `search-posix-non-boundary-edge` (a retained musl non-boundary mismatch) and `integrations-lessopen-suspend` (a helper suspension reproducer). None is in master's `cases.json`, so these behaviours are unchecked.
- **Recommendation:** Rebase each branch onto master, run its group with `make parity-test`, then either admit the case or record why the behaviour is out of scope in `docs/parity.md`. Delete each branch when done.
- **Fix with:** none
- **Effort:** S
