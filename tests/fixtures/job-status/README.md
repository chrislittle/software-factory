# job-status fixtures

`version-1.json` is the job-status sample as it was before job-status version
2 (SF-READ-WAIT-1, `docs/schema-changes.md`). A coordinator wrote status
comments of this shape before that change, so the readers must still accept
it. The Pester tests (`tests/unit/JobStatusComment.Tests.ps1`,
`tests/unit/StepTable.Tests.ps1`) and the node tests (`tests/js/app.test.js`)
read this one file. Do not change it: it stands for comments that are already
on GitHub.
