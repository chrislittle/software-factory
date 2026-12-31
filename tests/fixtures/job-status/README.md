# job-status fixtures

`version-1.json` is the job-status sample as it was before job-status version
2 (SF-READ-WAIT-1, `docs/schema-changes.md`). A coordinator wrote status
comments of this shape before that change, so the readers must still accept
it. The Pester tests (`tests/unit/JobStatusComment.Tests.ps1`,
`tests/unit/StepTable.Tests.ps1`) and the node tests (`tests/js/app.test.js`)
read this one file. Do not change it: it stands for comments that are already
on GitHub.

`version-2.json` is the job-status sample as it was before job-status version
3 (SF-DONE-MEANS-1, `docs/schema-changes.md`): it has no `doneMeans`. The
readers must still accept it, for the same reason. The same test files read
it. Do not change it.

`version-3.json` is the job-status sample as it was before job-status version
4 (SF-READ-WAIT-TIME-1): it has no `failedReadSince` and no `readWaitAt`. The
same rule applies. Do not change it.

`version-4.json` is the job-status sample as it was before job-status version
5 (SF-GUARD-STALE-LOOP-1): it has no `staleHead`. The same rule applies. Do
not change it.

`version-5.json` is the job-status sample as it was before job-status version
6 (SF-READY-TO-MERGE-1): it has no `ownerMerge`. The same rule applies. Do not
change it.

`security-pass-stall.json` is what the step table writes for the SR-06 job of
SF-SECURITY-PASS-STALL-1: a job at CI that changes a risky path with no
`risk:` label, and no security pass on record. It holds the labels after the
step (with `factory:needs-owner`) and the status document. The Pester test
(`tests/unit/StepTable.Tests.ps1`) fails when `Get-SfNextStep` writes anything
else, and the node test (`tests/js/app.test.js`) reads the same file through
the app's Your actions. Change it only when the step table's answer changes
on purpose.
