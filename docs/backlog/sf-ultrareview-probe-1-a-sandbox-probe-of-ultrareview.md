# SF-ULTRAREVIEW-PROBE-1: a sandbox probe says what ultrareview gives a script, and what it costs

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: probe, in the sandbox only. It needs the owner's go: each run uses one of three free runs, or usage credits.

> **Open board** | Waiting on the owner | 21 | **SF-ULTRAREVIEW-PROBE-1** | **Nobody has measured what `claude ultrareview` gives a script, so the factory cannot read its findings as a review** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that ultrareview fits the reviewer role as a paid choice. Every
fact about it comes from one page, read 2026-12-04
(https://code.claude.com/docs/en/ultrareview). It is a research preview.
The page does not give the shape of the `--json` output. Read again
2026-12-24, it says that a Team or Enterprise plan gets no free run.

**What the owner does first:** say yes to at most two runs, and say whether
they may use usage credits when no free run is left. The owner's sign-in on
the PC starts each run; the build session never holds a credential.

The probe runs against `factory-sandbox` only.

## What it must prove

- Probe 1, the output. Run `claude ultrareview <pull request> --json` on a
  sandbox pull request with a defect put in on purpose. Record the exit
  code, the time it took, and the fields of the output (with no content
  that names a person). Record whether the output names the commit that
  was reviewed.
- Probe 2, no findings. The same on a pull request with no defect. Record
  how the output says "no findings", and how that differs from a failed
  run.
- From both: whether the run was started with nothing pressed. Claude's
  page says that the subcommand asks to trust the folder, and that
  `--trust-workspace` answers it. Record every prompt that appeared.
- Whether a free run was used, or what the run cost in usage credits, from
  the owner's usage page.
- For each probe: passed, failed or Not known, with the pull request and
  the time. A probe that could not run is Not known, never a fail.
- The results in `docs/design.md` section 3a, with the date, and the
  output shape for SF-ULTRAREVIEW-ENTRY-1.
