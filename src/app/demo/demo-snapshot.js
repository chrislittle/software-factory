/* The example data of the demo mode of the app (SF-APP-DEMO-1, design
 * section 11, The demo mode). tools/Update-SfAppDemo.ps1 writes this file
 * from demo-snapshot.json: change that file, then run the tool.
 * tests/unit/AppDemo.Tests.ps1 fails when the two differ. */
window.SF_DEMO_SNAPSHOT = {
  "schemaVersion": 4,
  "repositories": [
    {
      "repository": "contoso/example-app",
      "readAt": "2026-11-28T12:00:00Z",
      "gitHubRequests": 61,
      "reads": {
        "issues": {
          "result": "ok",
          "readAt": "2026-11-28T12:00:01Z",
          "reason": null
        },
        "pullRequests": {
          "result": "ok",
          "readAt": "2026-11-28T12:00:02Z",
          "reason": null
        },
        "ciResultRuns": {
          "result": "ok",
          "readAt": "2026-11-28T12:00:03Z",
          "reason": null
        },
        "settings": {
          "result": "ok",
          "readAt": "2026-11-28T12:00:04Z",
          "reason": null
        },
        "registry": {
          "result": "ok",
          "readAt": "2026-11-28T12:00:05Z",
          "reason": null
        }
      },
      "jobs": [
        {
          "issue": 113,
          "title": "EX-IMPORT-3: The readme names the input file of the import step",
          "link": "https://github.com/contoso/example-app/issues/113",
          "open": true,
          "labels": [
            "factory:ci",
            "worker:copilot-cli-pc-builder",
            "round:1",
            "ready-to-merge"
          ],
          "updatedAt": "2026-11-28T11:40:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 113,
              "item": "EX-IMPORT-3",
              "state": "ci",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "1010101010101010101010101010101010101010",
                "link": "https://github.com/contoso/example-app/issues/113#issuecomment-11301"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "passed",
                "commit": "1010101010101010101010101010101010101010",
                "link": "https://github.com/contoso/example-app/actions/runs/7113"
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": {
                "commit": "1010101010101010101010101010101010101010",
                "pullRequest": 131,
                "command": "tools/Merge-SfJob.ps1 -Repository contoso/example-app -Job 113 -PullRequest 131"
              },
              "reason": "The guard allowed the merge at commit 1010101010101010101010101010101010101010. The owner makes the merge call with the merge command. Run: tools/Merge-SfJob.ps1 -Repository contoso/example-app -Job 113 -PullRequest 131",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/113#issuecomment-11300",
            "updatedAt": "2026-11-28T11:40:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:17:55Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "risky"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:19:00Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:19:30Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:19:00Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:26:50Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:19:00Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:27:55Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "1010101010101010101010101010101010101010",
              "tests": null,
              "session": "https://claude.ai/code/session_Example113R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:28:25Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:27:55Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example113R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:32:05Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T11:27:55Z",
              "commit": "1010101010101010101010101010101010101010",
              "tests": null,
              "session": "https://claude.ai/code/session_Example113R1",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 131
          }
        },
        {
          "issue": 112,
          "title": "EX-EXPORT-4: Split the export item into three parts",
          "link": "https://github.com/contoso/example-app/issues/112",
          "open": true,
          "labels": [
            "factory:to-sort",
            "factory:needs-owner",
            "scope:feature"
          ],
          "updatedAt": "2026-11-28T11:52:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 112,
              "item": "EX-EXPORT-4",
              "state": "to-sort",
              "round": 1,
              "workType": null,
              "ciRunners": null,
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": true,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The decider is not sure which work type takes the item. The job waits for the owner.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/112#issuecomment-11200",
            "updatedAt": "2026-11-28T11:52:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:51:30Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "feature",
                "complexity": "not-sure",
                "risk": "normal"
              }
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 111,
          "title": "The command prints its version",
          "link": "https://github.com/contoso/example-app/issues/111",
          "open": true,
          "labels": [
            "factory:building",
            "worker:claude-code-pc-builder",
            "round:1",
            "scope:one-job",
            "complexity:simple"
          ],
          "updatedAt": "2026-11-28T11:35:00Z",
          "status": {
            "result": "not-known",
            "document": null,
            "reason": "Not known: the status block is not valid JSON.",
            "commentLink": "https://github.com/contoso/example-app/issues/111#issuecomment-11100",
            "updatedAt": "2026-11-28T11:35:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:33:05Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:34:10Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:34:40Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:34:10Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 110,
          "title": "EX-IMPORT-2: The import step skips a blank line",
          "link": "https://github.com/contoso/example-app/issues/110",
          "open": true,
          "labels": [
            "factory:review",
            "factory:ci",
            "worker:copilot-cli-pc-builder",
            "round:1"
          ],
          "updatedAt": "2026-11-28T11:30:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 110,
              "item": "EX-IMPORT-2",
              "state": "review",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The reviewer reads the head commit.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/110#issuecomment-11000",
            "updatedAt": "2026-11-28T11:10:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:19:10Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:20:15Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:20:45Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:20:15Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:28:05Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:20:15Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:29:10Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "4444444444444444444444444444444444444444",
              "tests": null,
              "session": "https://claude.ai/code/session_Example110R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:29:40Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:29:10Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example110R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 125
          }
        },
        {
          "issue": 109,
          "title": "EX-SAMPLE-1: The sample script checks its input file",
          "link": "https://github.com/contoso/example-app/issues/109",
          "open": true,
          "labels": [
            "factory:ci",
            "factory:needs-owner",
            "worker:copilot-coding-agent",
            "round:3"
          ],
          "updatedAt": "2026-11-28T11:25:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 109,
              "item": "EX-SAMPLE-1",
              "state": "ci",
              "round": 3,
              "workType": "copilot-coding-agent",
              "ciRunners": "on-demand",
              "review": {
                "verdict": "ship",
                "commit": "9999999999999999999999999999999999999999",
                "link": "https://github.com/contoso/example-app/issues/109#issuecomment-10901"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "failed",
                "commit": "9999999999999999999999999999999999999999",
                "link": "https://github.com/contoso/example-app/actions/runs/7109"
              },
              "needsOwner": true,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "CI result failed in round 3 of 3. No round 4 starts. The job waits for the owner.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/109#issuecomment-10900",
            "updatedAt": "2026-11-28T11:25:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T10:35:10Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "complex",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T10:36:15Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T10:36:45Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T10:36:15Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T10:44:05Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T10:36:15Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T10:45:10Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "1111111111111111111111111111111111111111",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T10:45:40Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T10:45:10Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T10:49:20Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "FIX FIRST",
              "startedAt": "2026-11-28T10:45:10Z",
              "commit": "1111111111111111111111111111111111111111",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R1",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Medium",
                  "text": "The new switch has no effect when the output folder does not exist.",
                  "part": "must-fix"
                },
                {
                  "impact": "Low",
                  "text": "The help text does not name the default value.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T10:50:25Z",
              "worker": "builder",
              "round": 2,
              "workType": "copilot-coding-agent",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "1111111111111111111111111111111111111111",
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T10:50:55Z",
              "worker": "builder",
              "round": 2,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T10:50:25Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T10:59:15Z",
              "worker": "builder",
              "round": 2,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T10:50:25Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 46 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:00:20Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "2222222222222222222222222222222222222222",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:00:50Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:00:20Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:04:30Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "FIX FIRST",
              "startedAt": "2026-11-28T11:00:20Z",
              "commit": "2222222222222222222222222222222222222222",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R2",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Medium",
                  "text": "The new switch has no effect when the output folder does not exist.",
                  "part": "must-fix"
                },
                {
                  "impact": "Low",
                  "text": "The help text does not name the default value.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:05:35Z",
              "worker": "builder",
              "round": 3,
              "workType": "copilot-coding-agent",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "2222222222222222222222222222222222222222",
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:06:05Z",
              "worker": "builder",
              "round": 3,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:05:35Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:15:25Z",
              "worker": "builder",
              "round": 3,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:05:35Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 49 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:16:30Z",
              "worker": "reviewer",
              "round": 3,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "9999999999999999999999999999999999999999",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R3",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:17:00Z",
              "worker": "reviewer",
              "round": 3,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:16:30Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R3",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:20:40Z",
              "worker": "reviewer",
              "round": 3,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T11:16:30Z",
              "commit": "9999999999999999999999999999999999999999",
              "tests": null,
              "session": "https://claude.ai/code/session_Example109R3",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 130
          }
        },
        {
          "issue": 108,
          "title": "EX-RELEASE-2: The release workflow pins each action by its commit",
          "link": "https://github.com/contoso/example-app/issues/108",
          "open": true,
          "labels": [
            "factory:review",
            "factory:needs-owner",
            "worker:claude-code-pc-builder",
            "round:1",
            "risk:.github"
          ],
          "updatedAt": "2026-11-28T11:45:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 108,
              "item": "EX-RELEASE-2",
              "state": "review",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "8888888888888888888888888888888888888888",
                "link": "https://github.com/contoso/example-app/issues/108#issuecomment-10801"
              },
              "security": {
                "needed": true,
                "verdict": "pass",
                "commit": "8888888888888888888888888888888888888888",
                "link": "https://github.com/contoso/example-app/issues/108#issuecomment-10802"
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": true,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The item changes a workflow file, so the owner runs a branch scan.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/108#issuecomment-10800",
            "updatedAt": "2026-11-28T11:45:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:20:45Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "risky"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:21:50Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:22:20Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:21:50Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:29:40Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:21:50Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:30:45Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "8888888888888888888888888888888888888888",
              "tests": null,
              "session": "https://claude.ai/code/session_Example108R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:31:15Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:30:45Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example108R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:34:55Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T11:30:45Z",
              "commit": "8888888888888888888888888888888888888888",
              "tests": null,
              "session": "https://claude.ai/code/session_Example108R1",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:36:00Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "8888888888888888888888888888888888888888",
              "tests": null,
              "session": "https://claude.ai/code/session_Example108S1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:36:30Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:36:00Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example108S1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:40:40Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": null,
              "result": null,
              "verdict": "CLEAN",
              "startedAt": "2026-11-28T11:36:00Z",
              "commit": "8888888888888888888888888888888888888888",
              "tests": null,
              "session": "https://claude.ai/code/session_Example108S1",
              "model": "claude-opus-5-6",
              "findings": [],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 129
          }
        },
        {
          "issue": 107,
          "title": "EX-TEST-3: The test file covers an empty input",
          "link": "https://github.com/contoso/example-app/issues/107",
          "open": true,
          "labels": [
            "factory:ci",
            "worker:claude-cloud-builder",
            "round:2"
          ],
          "updatedAt": "2026-11-28T11:40:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 107,
              "item": "EX-TEST-3",
              "state": "ci",
              "round": 2,
              "workType": "claude-cloud-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "7777777777777777777777777777777777777777",
                "link": "https://github.com/contoso/example-app/issues/107#issuecomment-10701"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "failed",
                "commit": "7777777777777777777777777777777777777777",
                "link": "https://github.com/contoso/example-app/actions/runs/7107"
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "CI result failed on the head commit. The coordinator sends the job back to the builder for round 3.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/107#issuecomment-10700",
            "updatedAt": "2026-11-28T11:40:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:06:20Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:07:25Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example107B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:07:55Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:07:25Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example107B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:15:15Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:07:25Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": "https://claude.ai/code/session_Example107B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:16:20Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "3333333333333333333333333333333333333333",
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:16:50Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:16:20Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:20:30Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "FIX FIRST",
              "startedAt": "2026-11-28T11:16:20Z",
              "commit": "3333333333333333333333333333333333333333",
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R1",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Medium",
                  "text": "The new switch has no effect when the output folder does not exist.",
                  "part": "must-fix"
                },
                {
                  "impact": "Low",
                  "text": "The help text does not name the default value.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:21:35Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "3333333333333333333333333333333333333333",
              "tests": null,
              "session": "https://claude.ai/code/session_Example107B2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:22:05Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:21:35Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example107B2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:30:25Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:21:35Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 46 tests.",
              "session": "https://claude.ai/code/session_Example107B2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:31:30Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "7777777777777777777777777777777777777777",
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:32:00Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:31:30Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:35:40Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T11:31:30Z",
              "commit": "7777777777777777777777777777777777777777",
              "tests": null,
              "session": "https://claude.ai/code/session_Example107R2",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 128
          }
        },
        {
          "issue": 106,
          "title": "EX-OUTPUT-1: The output folder is made when it is missing",
          "link": "https://github.com/contoso/example-app/issues/106",
          "open": true,
          "labels": [
            "factory:review",
            "worker:copilot-cli-pc-builder",
            "round:1",
            "risk:src"
          ],
          "updatedAt": "2026-11-28T11:20:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 106,
              "item": "EX-OUTPUT-1",
              "state": "review",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "6666666666666666666666666666666666666666",
                "link": "https://github.com/contoso/example-app/issues/106#issuecomment-10601"
              },
              "security": {
                "needed": true,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The security reviewer reads the head commit.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/106#issuecomment-10600",
            "updatedAt": "2026-11-28T11:20:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:03:55Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "risky"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:05:00Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:05:30Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:05:00Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:12:50Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-cli-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T11:05:00Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:13:55Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "6666666666666666666666666666666666666666",
              "tests": null,
              "session": "https://claude.ai/code/session_Example106R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:14:25Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:13:55Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example106R1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:18:05Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T11:13:55Z",
              "commit": "6666666666666666666666666666666666666666",
              "tests": null,
              "session": "https://claude.ai/code/session_Example106R1",
              "model": "claude-opus-5-6",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:19:10Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "6666666666666666666666666666666666666666",
              "tests": null,
              "session": "https://claude.ai/code/session_Example106S1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:19:40Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:19:10Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example106S1",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 127
          }
        },
        {
          "issue": 105,
          "title": "EX-SETTINGS-2: The settings reader refuses an empty file",
          "link": "https://github.com/contoso/example-app/issues/105",
          "open": true,
          "labels": [
            "factory:building",
            "worker:claude-cloud-builder",
            "round:2"
          ],
          "updatedAt": "2026-11-28T11:15:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 105,
              "item": "EX-SETTINGS-2",
              "state": "building",
              "round": 2,
              "workType": "claude-cloud-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "fix",
                "commit": "5555555555555555555555555555555555555555",
                "link": "https://github.com/contoso/example-app/issues/105#issuecomment-10501"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The reviewer asked for a fix. The builder works on round 2.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/105#issuecomment-10500",
            "updatedAt": "2026-11-28T11:15:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T10:58:53Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T10:59:58Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:00:28Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T10:59:58Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "extra-session",
              "at": "2026-11-28T11:00:29Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T10:59:58Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105X1",
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T11:07:49Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T10:59:58Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": "https://claude.ai/code/session_Example105B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:08:54Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "5555555555555555555555555555555555555555",
              "tests": null,
              "session": "https://claude.ai/code/session_Example105R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:09:24Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:08:54Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T11:13:04Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "FIX FIRST",
              "startedAt": "2026-11-28T11:08:54Z",
              "commit": "5555555555555555555555555555555555555555",
              "tests": null,
              "session": "https://claude.ai/code/session_Example105R1",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Medium",
                  "text": "The new switch has no effect when the output folder does not exist.",
                  "part": "must-fix"
                },
                {
                  "impact": "Low",
                  "text": "The help text does not name the default value.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:14:09Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "5555555555555555555555555555555555555555",
              "tests": null,
              "session": "https://claude.ai/code/session_Example105B2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:14:39Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:14:09Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105B2",
              "model": "claude-opus-5-6",
              "findings": null,
              "facts": null
            },
            {
              "kind": "extra-session",
              "at": "2026-11-28T11:14:40Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:14:09Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example105X2",
              "model": null,
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 126
          }
        },
        {
          "issue": 104,
          "title": "EX-HELP-1: The help text lists every parameter",
          "link": "https://github.com/contoso/example-app/issues/104",
          "open": true,
          "labels": [
            "factory:building",
            "worker:copilot-coding-agent",
            "round:1"
          ],
          "updatedAt": "2026-11-28T11:05:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 104,
              "item": "EX-HELP-1",
              "state": "building",
              "round": 1,
              "workType": "copilot-coding-agent",
              "ciRunners": "on-demand",
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The builder started on round 1.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/104#issuecomment-10400",
            "updatedAt": "2026-11-28T11:05:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:03:05Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:04:10Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:04:40Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:04:10Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 103,
          "title": "EX-REPORT-1: The report tool writes one summary line",
          "link": "https://github.com/contoso/example-app/issues/103",
          "open": true,
          "labels": [
            "factory:building",
            "worker:claude-code-pc-builder",
            "round:1",
            "scope:one-job",
            "complexity:simple"
          ],
          "updatedAt": "2026-11-28T11:50:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 103,
              "item": "EX-REPORT-1",
              "state": "building",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The builder started on round 1.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/103#issuecomment-10300",
            "updatedAt": "2026-11-28T11:50:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T11:48:05Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T11:49:10Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T11:49:40Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T11:49:10Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 102,
          "title": "EX-LOG-1: The log file names the day it was written",
          "link": "https://github.com/contoso/example-app/issues/102",
          "open": true,
          "labels": [
            "factory:ready",
            "scope:one-job",
            "complexity:simple"
          ],
          "updatedAt": "2026-11-28T10:40:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 102,
              "item": "EX-LOG-1",
              "state": "ready",
              "round": 1,
              "workType": null,
              "ciRunners": null,
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The job waits for a free builder slot.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/102#issuecomment-10200",
            "updatedAt": "2026-11-28T10:40:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T10:39:30Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 101,
          "title": "The export tool accepts a date range",
          "link": "https://github.com/contoso/example-app/issues/101",
          "open": true,
          "labels": [
            "factory:to-sort"
          ],
          "updatedAt": "2026-11-28T11:55:00Z",
          "status": {
            "result": "none",
            "document": null,
            "reason": null,
            "commentLink": null,
            "updatedAt": null
          },
          "events": [],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 99,
          "title": "EX-ARCHIVE-1: The archive step keeps the newest ten files",
          "link": "https://github.com/contoso/example-app/issues/99",
          "open": false,
          "labels": [
            "factory:review",
            "worker:claude-code-pc-builder",
            "round:1"
          ],
          "updatedAt": "2026-11-27T15:00:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 99,
              "item": "EX-ARCHIVE-1",
              "state": "review",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The reviewer reads the head commit.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/99#issuecomment-9900",
            "updatedAt": "2026-11-27T14:00:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-27T14:49:10Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-27T14:50:15Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-27T14:50:45Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-27T14:50:15Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-27T14:58:05Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-27T14:50:15Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-27T14:59:10Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "running",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
              "tests": null,
              "session": "https://claude.ai/code/session_Example99R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-27T14:59:40Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-27T14:59:10Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example99R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 98,
          "title": "EX-CONFIG-1: The config file has a schema",
          "link": "https://github.com/contoso/example-app/issues/98",
          "open": false,
          "labels": [
            "factory:merged",
            "worker:claude-cloud-builder",
            "round:2"
          ],
          "updatedAt": "2026-11-28T09:30:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 98,
              "item": "EX-CONFIG-1",
              "state": "merged",
              "round": 2,
              "workType": "claude-cloud-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
                "link": "https://github.com/contoso/example-app/issues/98#issuecomment-9801"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "passed",
                "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
                "link": "https://github.com/contoso/example-app/actions/runs/798"
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The guard found every proof. The pull request is merged at commit bbbbbbb.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": {
                "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
                "reviewLink": "https://github.com/contoso/example-app/issues/98#issuecomment-9801",
                "ciRunLink": "https://github.com/contoso/example-app/actions/runs/798"
              }
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/98#issuecomment-9800",
            "updatedAt": "2026-11-28T09:30:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T08:55:20Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T08:56:25Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example98B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T08:56:55Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T08:56:25Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example98B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T09:04:15Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T08:56:25Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": "https://claude.ai/code/session_Example98B1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T09:05:20Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T09:05:50Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T09:05:20Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T09:09:30Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "FIX FIRST",
              "startedAt": "2026-11-28T09:05:20Z",
              "commit": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R1",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Medium",
                  "text": "The new switch has no effect when the output folder does not exist.",
                  "part": "must-fix"
                },
                {
                  "impact": "Low",
                  "text": "The help text does not name the default value.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T09:10:35Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
              "tests": null,
              "session": "https://claude.ai/code/session_Example98B2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T09:11:05Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T09:10:35Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example98B2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T09:19:25Z",
              "worker": "builder",
              "round": 2,
              "workType": "claude-cloud-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T09:10:35Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 46 tests.",
              "session": "https://claude.ai/code/session_Example98B2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T09:20:30Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T09:21:00Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T09:20:30Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R2",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T09:24:40Z",
              "worker": "reviewer",
              "round": 2,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T09:20:30Z",
              "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
              "tests": null,
              "session": "https://claude.ai/code/session_Example98R2",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 124
          }
        },
        {
          "issue": 97,
          "title": "EX-EXPORT-1: The old export step is removed",
          "link": "https://github.com/contoso/example-app/issues/97",
          "open": false,
          "labels": [
            "factory:stopped"
          ],
          "updatedAt": "2026-11-27T16:00:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 97,
              "item": "EX-EXPORT-1",
              "state": "stopped",
              "round": 1,
              "workType": null,
              "ciRunners": null,
              "review": {
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "none",
                "commit": null,
                "link": null
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The owner stopped the job. Another item replaces it.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": null
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/97#issuecomment-9700",
            "updatedAt": "2026-11-27T16:00:00Z"
          },
          "events": [],
          "pullRequest": {
            "result": "none",
            "number": null
          }
        },
        {
          "issue": 96,
          "title": "EX-README-1: The readme names each command",
          "link": "https://github.com/contoso/example-app/issues/96",
          "open": false,
          "labels": [
            "factory:merged",
            "worker:copilot-coding-agent",
            "round:1"
          ],
          "updatedAt": "2026-11-28T08:10:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 96,
              "item": "EX-README-1",
              "state": "merged",
              "round": 1,
              "workType": "copilot-coding-agent",
              "ciRunners": "on-demand",
              "review": {
                "verdict": "ship",
                "commit": "cccccccccccccccccccccccccccccccccccccccc",
                "link": "https://github.com/contoso/example-app/issues/96#issuecomment-9601"
              },
              "security": {
                "needed": false,
                "verdict": "none",
                "commit": null,
                "link": null
              },
              "ciResult": {
                "result": "passed",
                "commit": "cccccccccccccccccccccccccccccccccccccccc",
                "link": "https://github.com/contoso/example-app/actions/runs/796"
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The guard found every proof. The pull request is merged at commit ccccccc.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": {
                "commit": "cccccccccccccccccccccccccccccccccccccccc",
                "reviewLink": "https://github.com/contoso/example-app/issues/96#issuecomment-9601",
                "ciRunLink": "https://github.com/contoso/example-app/actions/runs/796"
              }
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/96#issuecomment-9600",
            "updatedAt": "2026-11-28T08:10:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-28T07:50:30Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "normal"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-28T07:51:35Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T07:52:05Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T07:51:35Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-28T07:59:25Z",
              "worker": "builder",
              "round": 1,
              "workType": "copilot-coding-agent",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-28T07:51:35Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-28T08:00:30Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "cccccccccccccccccccccccccccccccccccccccc",
              "tests": null,
              "session": "https://claude.ai/code/session_Example96R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-28T08:01:00Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-28T08:00:30Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example96R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-28T08:04:40Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-28T08:00:30Z",
              "commit": "cccccccccccccccccccccccccccccccccccccccc",
              "tests": null,
              "session": "https://claude.ai/code/session_Example96R1",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 123
          }
        },
        {
          "issue": 95,
          "title": "EX-DATE-1: The date parser reads a time zone",
          "link": "https://github.com/contoso/example-app/issues/95",
          "open": false,
          "labels": [
            "factory:merged",
            "worker:claude-code-pc-builder",
            "round:1",
            "risk:src"
          ],
          "updatedAt": "2026-11-27T17:20:00Z",
          "status": {
            "result": "ok",
            "document": {
              "schemaVersion": 6,
              "issue": 95,
              "item": "EX-DATE-1",
              "state": "merged",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "ciRunners": "fixed",
              "review": {
                "verdict": "ship",
                "commit": "dddddddddddddddddddddddddddddddddddddddd",
                "link": "https://github.com/contoso/example-app/issues/95#issuecomment-9501"
              },
              "security": {
                "needed": true,
                "verdict": "pass",
                "commit": "dddddddddddddddddddddddddddddddddddddddd",
                "link": "https://github.com/contoso/example-app/issues/95#issuecomment-9502"
              },
              "ciResult": {
                "result": "passed",
                "commit": "dddddddddddddddddddddddddddddddddddddddd",
                "link": "https://github.com/contoso/example-app/actions/runs/795"
              },
              "needsOwner": false,
              "failedReadRuns": 0,
              "failedReadSince": null,
              "readWaitAt": null,
              "staleHead": null,
              "ownerMerge": null,
              "reason": "The guard found every proof. The pull request is merged at commit ddddddd.",
              "doneMeans": {
                "answer": "none",
                "sentences": []
              },
              "merge": {
                "commit": "dddddddddddddddddddddddddddddddddddddddd",
                "reviewLink": "https://github.com/contoso/example-app/issues/95#issuecomment-9501",
                "ciRunLink": "https://github.com/contoso/example-app/actions/runs/795"
              }
            },
            "reason": null,
            "commentLink": "https://github.com/contoso/example-app/issues/95#issuecomment-9500",
            "updatedAt": "2026-11-27T17:20:00Z"
          },
          "events": [
            {
              "kind": "sorted",
              "at": "2026-11-27T16:54:45Z",
              "worker": "decider",
              "round": null,
              "workType": null,
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": {
                "intake": "eligible",
                "scope": "one-job",
                "complexity": "simple",
                "risk": "risky"
              }
            },
            {
              "kind": "started",
              "at": "2026-11-27T16:55:50Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-27T16:56:20Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-27T16:55:50Z",
              "commit": null,
              "tests": null,
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "ended",
              "at": "2026-11-27T17:03:40Z",
              "worker": "builder",
              "round": 1,
              "workType": "claude-code-pc-builder",
              "state": null,
              "result": "finished",
              "verdict": null,
              "startedAt": "2026-11-27T16:55:50Z",
              "commit": null,
              "tests": "passed. The test command of the repository ran 43 tests.",
              "session": null,
              "model": null,
              "findings": null,
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-27T17:04:45Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "dddddddddddddddddddddddddddddddddddddddd",
              "tests": null,
              "session": "https://claude.ai/code/session_Example95R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-27T17:05:15Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-27T17:04:45Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example95R1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-27T17:08:55Z",
              "worker": "reviewer",
              "round": 1,
              "workType": "claude-cloud-reviewer",
              "state": null,
              "result": null,
              "verdict": "SHIP",
              "startedAt": "2026-11-27T17:04:45Z",
              "commit": "dddddddddddddddddddddddddddddddddddddddd",
              "tests": null,
              "session": "https://claude.ai/code/session_Example95R1",
              "model": "claude-opus-5-5",
              "findings": [
                {
                  "impact": "Low",
                  "text": "One comment in the test file is not correct any more.",
                  "part": "note"
                }
              ],
              "facts": null
            },
            {
              "kind": "started",
              "at": "2026-11-27T17:10:00Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": "finished",
              "result": null,
              "verdict": null,
              "startedAt": null,
              "commit": "dddddddddddddddddddddddddddddddddddddddd",
              "tests": null,
              "session": "https://claude.ai/code/session_Example95S1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "claimed",
              "at": "2026-11-27T17:10:30Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": null,
              "result": null,
              "verdict": null,
              "startedAt": "2026-11-27T17:10:00Z",
              "commit": null,
              "tests": null,
              "session": "https://claude.ai/code/session_Example95S1",
              "model": "claude-opus-5-5",
              "findings": null,
              "facts": null
            },
            {
              "kind": "verdict",
              "at": "2026-11-27T17:14:40Z",
              "worker": "security-reviewer",
              "round": 1,
              "workType": "claude-cloud-security-reviewer",
              "state": null,
              "result": null,
              "verdict": "CLEAN",
              "startedAt": "2026-11-27T17:10:00Z",
              "commit": "dddddddddddddddddddddddddddddddddddddddd",
              "tests": null,
              "session": "https://claude.ai/code/session_Example95S1",
              "model": "claude-opus-5-5",
              "findings": [],
              "facts": null
            }
          ],
          "pullRequest": {
            "result": "one",
            "number": 122
          }
        }
      ],
      "leftOutIssues": [],
      "pullRequests": [
        {
          "number": 131,
          "title": "EX-IMPORT-3: the readme names the input file of the import step",
          "link": "https://github.com/contoso/example-app/pull/131",
          "state": "open",
          "draft": false,
          "headCommit": "1010101010101010101010101010101010101010",
          "closesIssues": [
            113
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "success",
              "commit": "1010101010101010101010101010101010101010",
              "link": "https://github.com/contoso/example-app/actions/runs/7113",
              "completedAt": "2026-11-28T11:39:00Z"
            }
          ]
        },
        {
          "number": 130,
          "title": "EX-SAMPLE-1: the sample script checks its input file",
          "link": "https://github.com/contoso/example-app/pull/130",
          "state": "open",
          "draft": false,
          "headCommit": "9999999999999999999999999999999999999999",
          "closesIssues": [
            109
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "failure",
              "commit": "9999999999999999999999999999999999999999",
              "link": "https://github.com/contoso/example-app/actions/runs/7109",
              "completedAt": "2026-11-28T11:24:00Z"
            }
          ]
        },
        {
          "number": 129,
          "title": "EX-RELEASE-2: the release workflow pins each action by its commit",
          "link": "https://github.com/contoso/example-app/pull/129",
          "state": "open",
          "draft": false,
          "headCommit": "8888888888888888888888888888888888888888",
          "closesIssues": [
            108
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "success",
              "commit": "8888888888888888888888888888888888888888",
              "link": "https://github.com/contoso/example-app/actions/runs/7108",
              "completedAt": "2026-11-28T11:44:00Z"
            }
          ]
        },
        {
          "number": 128,
          "title": "EX-TEST-3: the test file covers an empty input",
          "link": "https://github.com/contoso/example-app/pull/128",
          "state": "open",
          "draft": false,
          "headCommit": "7777777777777777777777777777777777777777",
          "closesIssues": [
            107
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "failure",
              "commit": "7777777777777777777777777777777777777777",
              "link": "https://github.com/contoso/example-app/actions/runs/7107",
              "completedAt": "2026-11-28T11:39:00Z"
            }
          ]
        },
        {
          "number": 127,
          "title": "EX-OUTPUT-1: the output folder is made when it is missing",
          "link": "https://github.com/contoso/example-app/pull/127",
          "state": "open",
          "draft": false,
          "headCommit": "6666666666666666666666666666666666666666",
          "closesIssues": [
            106
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "in_progress",
              "conclusion": null,
              "commit": "6666666666666666666666666666666666666666",
              "link": "https://github.com/contoso/example-app/actions/runs/7106",
              "completedAt": null
            }
          ]
        },
        {
          "number": 126,
          "title": "EX-SETTINGS-2: the settings reader refuses an empty file",
          "link": "https://github.com/contoso/example-app/pull/126",
          "state": "open",
          "draft": true,
          "headCommit": "5555555555555555555555555555555555555555",
          "closesIssues": [
            105
          ],
          "mergedAt": null,
          "ciResultRuns": []
        },
        {
          "number": 125,
          "title": "EX-IMPORT-2: the import step skips a blank line",
          "link": "https://github.com/contoso/example-app/pull/125",
          "state": "open",
          "draft": false,
          "headCommit": "4444444444444444444444444444444444444444",
          "closesIssues": [
            110
          ],
          "mergedAt": null,
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "cancelled",
              "commit": "4444444444444444444444444444444444444444",
              "link": "https://github.com/contoso/example-app/actions/runs/7110",
              "completedAt": "2026-11-28T11:29:00Z"
            }
          ]
        },
        {
          "number": 124,
          "title": "EX-CONFIG-1: the config file has a schema",
          "link": "https://github.com/contoso/example-app/pull/124",
          "state": "merged",
          "draft": false,
          "headCommit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
          "closesIssues": [
            98
          ],
          "mergedAt": "2026-11-28T09:29:00Z",
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "success",
              "commit": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
              "link": "https://github.com/contoso/example-app/actions/runs/798",
              "completedAt": "2026-11-28T09:28:00Z"
            }
          ]
        },
        {
          "number": 123,
          "title": "EX-README-1: the readme names each command",
          "link": "https://github.com/contoso/example-app/pull/123",
          "state": "merged",
          "draft": false,
          "headCommit": "cccccccccccccccccccccccccccccccccccccccc",
          "closesIssues": [
            96
          ],
          "mergedAt": "2026-11-28T08:09:00Z",
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "success",
              "commit": "cccccccccccccccccccccccccccccccccccccccc",
              "link": "https://github.com/contoso/example-app/actions/runs/796",
              "completedAt": "2026-11-28T08:08:00Z"
            }
          ]
        },
        {
          "number": 122,
          "title": "EX-DATE-1: the date parser reads a time zone",
          "link": "https://github.com/contoso/example-app/pull/122",
          "state": "merged",
          "draft": false,
          "headCommit": "dddddddddddddddddddddddddddddddddddddddd",
          "closesIssues": [
            95
          ],
          "mergedAt": "2026-11-27T17:19:00Z",
          "ciResultRuns": [
            {
              "status": "completed",
              "conclusion": "success",
              "commit": "dddddddddddddddddddddddddddddddddddddddd",
              "link": "https://github.com/contoso/example-app/actions/runs/795",
              "completedAt": "2026-11-27T17:18:00Z"
            }
          ]
        }
      ],
      "settings": {
        "result": "ok",
        "document": {
          "schemaVersion": 10,
          "risk": {
            "securityPassPaths": [
              ".github/**",
              ".factory/**",
              "src/**/external/**"
            ],
            "layer2ScanPaths": [
              "infra/**",
              ".github/workflows/release*.yml"
            ]
          },
          "versionLimits": {
            "patch": {
              "mustItems": 15,
              "paidTestItems": 1,
              "securityPassItems": 4,
              "mustItemsInOneArea": 3
            },
            "minor": {
              "mustItems": 30,
              "paidTestItems": 1,
              "securityPassItems": 4,
              "mustItemsInOneArea": 3
            }
          },
          "paidTests": [
            {
              "name": "paid-service-check",
              "what": "A test that calls one paid service once and spends part of the paid test budget."
            }
          ],
          "ciRunners": [
            "ubuntu-latest"
          ],
          "release": {
            "workflow": "release.yml",
            "publicRepository": "contoso/example-app-public",
            "laterSteps": [
              {
                "what": "A workflow copies the tag into the public repository and opens a pull request there.",
                "workflow": "publish-copy.yml",
                "repository": "target",
                "startedBy": "factory"
              },
              {
                "what": "The public repository's CI runs on that pull request.",
                "workflow": null,
                "repository": "public",
                "startedBy": "event"
              },
              {
                "what": "The owner merges that pull request.",
                "workflow": null,
                "repository": "public",
                "startedBy": "owner"
              },
              {
                "what": "A workflow tags and publishes the public release.",
                "workflow": "publish-release.yml",
                "repository": "public",
                "startedBy": "event"
              }
            ]
          },
          "complexity": {
            "simple": {
              "definition": "The item says exactly what to change. The change follows a pattern that the repository already has. One builder can finish it in one round.",
              "runsOn": [
                "pc",
                "github-hosted-runner",
                "anthropic-cloud"
              ]
            },
            "complex": {
              "definition": "The change needs a design choice that the item does not make, changes many parts, or has a rule that is hard to test.",
              "runsOn": [
                "pc",
                "anthropic-cloud"
              ]
            }
          },
          "laterVersionBuilderShare": 1,
          "factoryMergesByItself": false,
          "spendLimits": {
            "azureUsdPerMonth": 0,
            "claudeApiUsdPerMonth": 20,
            "paidReviewsPerMonth": 0,
            "routineRunsPerHour": 20,
            "paidTestUsdPerMonth": 5
          },
          "mergeCall": "not-decided",
          "trustedSources": [
            {
              "kind": "coordinator",
              "login": "contoso-owner",
              "performedViaGitHubApp": "claude"
            },
            {
              "kind": "reviewer",
              "login": "contoso-owner",
              "performedViaGitHubApp": "claude"
            },
            {
              "kind": "securityReviewer",
              "login": "contoso-owner",
              "performedViaGitHubApp": "claude"
            },
            {
              "kind": "layer2ScanRecord",
              "login": "contoso-owner",
              "performedViaGitHubApp": null
            }
          ],
          "owners": [
            "contoso-owner"
          ],
          "controlIssue": 1,
          "versionInWork": "1.1.2",
          "coordinator": {
            "lockIssue": 1
          }
        },
        "reason": null
      },
      "registry": {
        "result": "ok",
        "document": {
          "schemaVersion": 5,
          "workTypes": [
            {
              "key": "claude-code-pc-builder",
              "name": "Claude Code builder on the PC",
              "roles": [
                "builder"
              ],
              "product": "Claude Code, with the target's builder agent",
              "model": "Claude Opus 5.6",
              "runsOn": "pc",
              "canDo": [
                "pc-tools",
                "local-suite",
                "risky-path"
              ],
              "ciRunners": [
                "ubuntu-latest"
              ],
              "limit": {
                "scope": "shared",
                "group": "pc",
                "max": 4,
                "reason": "Each PC builder runs the full suite on the owner's PC. At most 2 suites run at once."
              },
              "order": 30,
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "proven",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/claude-code-pc-builder/start.ps1",
                "status": ".factory/work-types/claude-code-pc-builder/status.ps1",
                "stop": ".factory/work-types/claude-code-pc-builder/stop.ps1"
              },
              "needs": "claude",
              "agentFile": {
                "path": ".claude/agents/factory-builder.md",
                "role": "builder"
              }
            },
            {
              "key": "copilot-cli-pc-builder",
              "name": "GitHub Copilot CLI builder on the PC",
              "roles": [
                "builder"
              ],
              "product": "GitHub Copilot CLI",
              "model": "The model set in GitHub Copilot CLI, or fixed by an organization setting",
              "runsOn": "pc",
              "canDo": [
                "pc-tools",
                "local-suite",
                "risky-path"
              ],
              "ciRunners": [
                "ubuntu-latest"
              ],
              "limit": {
                "scope": "shared",
                "group": "pc",
                "max": 4,
                "reason": "Each PC builder runs the full suite on the owner's PC. At most 2 suites run at once."
              },
              "order": 40,
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's GitHub Copilot plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/copilot-cli-pc-builder/start.ps1",
                "status": ".factory/work-types/copilot-cli-pc-builder/status.ps1",
                "stop": ".factory/work-types/copilot-cli-pc-builder/stop.ps1"
              },
              "needs": "copilot-cli",
              "agentFile": {
                "path": ".github/agents/factory-builder.agent.md",
                "role": "builder"
              },
              "measuredBy": [
                "SF-COPILOT-CLI-1"
              ]
            },
            {
              "key": "copilot-coding-agent",
              "name": "Copilot cloud agent builder",
              "roles": [
                "builder"
              ],
              "product": "Copilot cloud agent, which starts from an issue assignment",
              "model": "GPT-6.1 Sol",
              "runsOn": "github-hosted-runner",
              "canDo": [],
              "ciRunners": [
                "ubuntu-latest"
              ],
              "limit": {
                "scope": "each-job",
                "reason": "One agent works on each issue. It runs on a GitHub-hosted runner, not on the PC."
              },
              "order": 10,
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's GitHub Copilot plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/copilot-coding-agent/start.ps1",
                "status": ".factory/work-types/copilot-coding-agent/status.ps1",
                "stop": ".factory/work-types/copilot-coding-agent/stop.ps1"
              },
              "needs": "copilot-coding-agent",
              "measuredBy": [
                "SF-COPILOT-AGENT-1"
              ]
            },
            {
              "key": "claude-cloud-builder",
              "name": "Claude cloud builder",
              "roles": [
                "builder"
              ],
              "product": "A Claude Code cloud scheduled task or Claude Managed Agents",
              "model": "Newest Claude Opus",
              "runsOn": "anthropic-cloud",
              "canDo": [
                "risky-path"
              ],
              "ciRunners": [
                "ubuntu-latest"
              ],
              "limit": {
                "scope": "each-job",
                "reason": "One builder works on each issue in Anthropic's cloud, not on the PC."
              },
              "order": 20,
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's Claude plan, or the Claude API credit",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/claude-cloud-builder/start.ps1",
                "status": ".factory/work-types/claude-cloud-builder/status.ps1",
                "stop": ".factory/work-types/claude-cloud-builder/stop.ps1"
              },
              "needs": "claude",
              "agentFile": {
                "path": ".claude/agents/factory-builder.md",
                "role": "builder"
              },
              "measuredBy": [
                "SF-CLOUD-BUILDER-1"
              ]
            },
            {
              "key": "claude-cloud-reviewer",
              "name": "Claude cloud reviewer",
              "roles": [
                "reviewer"
              ],
              "product": "A Claude Code cloud scheduled task, with the target's reviewer agent",
              "model": "Newest Claude Opus",
              "runsOn": "anthropic-cloud",
              "canDo": [],
              "ciRunners": [],
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/claude-cloud-reviewer/start.ps1",
                "status": ".factory/work-types/claude-cloud-reviewer/status.ps1",
                "stop": ".factory/work-types/claude-cloud-reviewer/stop.ps1"
              },
              "needs": "claude",
              "agentFile": {
                "path": ".claude/agents/factory-reviewer.md",
                "role": "reviewer"
              }
            },
            {
              "key": "claude-cloud-security-reviewer",
              "name": "Claude cloud security reviewer",
              "roles": [
                "security-reviewer"
              ],
              "product": "A Claude Code cloud scheduled task, with the target's security reviewer agent",
              "model": "Newest Claude Opus",
              "runsOn": "anthropic-cloud",
              "canDo": [],
              "ciRunners": [],
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/claude-cloud-security-reviewer/start.ps1",
                "status": ".factory/work-types/claude-cloud-security-reviewer/status.ps1",
                "stop": ".factory/work-types/claude-cloud-security-reviewer/stop.ps1"
              },
              "needs": "claude",
              "agentFile": {
                "path": ".claude/agents/factory-security-reviewer.md",
                "role": "security-reviewer"
              }
            },
            {
              "key": "copilot-code-review",
              "name": "Copilot code review at Max",
              "roles": [
                "reviewer"
              ],
              "product": "GitHub Copilot code review, effort Max",
              "model": "GitHub chooses the models",
              "runsOn": "github-hosted-runner",
              "canDo": [],
              "ciRunners": [],
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's GitHub Copilot plan, about $10 for each review",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/copilot-code-review/start.ps1",
                "status": ".factory/work-types/copilot-code-review/status.ps1",
                "stop": ".factory/work-types/copilot-code-review/stop.ps1"
              },
              "needs": "copilot-plan"
            },
            {
              "key": "copilot-cli-reviewer",
              "name": "Copilot CLI reviewer",
              "roles": [
                "reviewer"
              ],
              "product": "GitHub Copilot CLI, with the target's reviewer agent",
              "model": "The model set in GitHub Copilot CLI, or fixed by an organization setting",
              "runsOn": "to-prove",
              "canDo": [],
              "ciRunners": [],
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's GitHub Copilot plan",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/copilot-cli-reviewer/start.ps1",
                "status": ".factory/work-types/copilot-cli-reviewer/status.ps1",
                "stop": ".factory/work-types/copilot-cli-reviewer/stop.ps1"
              },
              "needs": "copilot-cli",
              "agentFile": {
                "path": ".github/agents/factory-reviewer.agent.md",
                "role": "reviewer"
              }
            },
            {
              "key": "copilot-cli-security-reviewer",
              "name": "Copilot CLI security reviewer",
              "roles": [
                "security-reviewer"
              ],
              "product": "GitHub Copilot CLI, with the security-review skill",
              "model": "The model set in GitHub Copilot CLI, or fixed by an organization setting",
              "runsOn": "to-prove",
              "canDo": [],
              "ciRunners": [],
              "timeLimitMinutes": 1440,
              "paidBy": "The owner's GitHub Copilot plan",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/copilot-cli-security-reviewer/start.ps1",
                "status": ".factory/work-types/copilot-cli-security-reviewer/status.ps1",
                "stop": ".factory/work-types/copilot-cli-security-reviewer/stop.ps1"
              },
              "needs": "copilot-cli",
              "agentFile": {
                "path": ".github/agents/factory-security-reviewer.agent.md",
                "role": "security-reviewer"
              }
            },
            {
              "key": "routines-coordinator",
              "name": "Coordinator as a cloud scheduled task",
              "roles": [
                "coordinator"
              ],
              "product": "Claude Code cloud scheduled tasks",
              "model": "Newest Claude Opus",
              "runsOn": "anthropic-cloud",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/routines-coordinator/start.ps1",
                "status": ".factory/work-types/routines-coordinator/status.ps1",
                "stop": ".factory/work-types/routines-coordinator/stop.ps1"
              },
              "needs": "claude",
              "measuredBy": [
                "SF-ROUTINE-PROBES-1"
              ]
            },
            {
              "key": "github-actions-coordinator",
              "name": "GitHub Actions workflow coordinator",
              "roles": [
                "coordinator"
              ],
              "product": "A GitHub Actions workflow in the target",
              "model": "No model: the step table and the guard are plain code",
              "runsOn": "github-hosted-runner",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The target's GitHub Actions minutes",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/github-actions-coordinator/start.ps1",
                "status": ".factory/work-types/github-actions-coordinator/status.ps1",
                "stop": ".factory/work-types/github-actions-coordinator/stop.ps1"
              },
              "needs": "none"
            },
            {
              "key": "azure-functions-coordinator",
              "name": "Azure Functions app coordinator",
              "roles": [
                "coordinator"
              ],
              "product": "An Azure Functions app (Flex Consumption)",
              "model": "No model: the step table and the guard are plain code",
              "runsOn": "azure-functions",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's Azure subscription",
              "on": false,
              "proof": "not-built",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/azure-functions-coordinator/start.ps1",
                "status": ".factory/work-types/azure-functions-coordinator/status.ps1",
                "stop": ".factory/work-types/azure-functions-coordinator/stop.ps1"
              },
              "needs": "azure"
            },
            {
              "key": "routine-decider",
              "name": "Decider as a cloud scheduled task",
              "roles": [
                "decider"
              ],
              "product": "A Claude Code cloud scheduled task",
              "model": "Newest Claude Opus",
              "runsOn": "anthropic-cloud",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/routine-decider/start.ps1",
                "status": ".factory/work-types/routine-decider/status.ps1",
                "stop": ".factory/work-types/routine-decider/stop.ps1"
              },
              "needs": "claude",
              "measuredBy": [
                "SF-DECIDER-1"
              ]
            },
            {
              "key": "claude-api-decider",
              "name": "Claude API decider",
              "roles": [
                "decider"
              ],
              "product": "The Claude API",
              "model": "Claude Opus 5.6",
              "runsOn": "anthropic-cloud",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The Claude API credit of the owner's plan",
              "on": true,
              "proof": "to-prove",
              "ownerAcceptsUnproven": true,
              "scripts": {
                "start": ".factory/work-types/claude-api-decider/start.ps1",
                "status": ".factory/work-types/claude-api-decider/status.ps1",
                "stop": ".factory/work-types/claude-api-decider/stop.ps1"
              },
              "needs": "claude"
            },
            {
              "key": "copilot-cli-decider",
              "name": "GitHub Copilot CLI decider",
              "roles": [
                "decider"
              ],
              "product": "GitHub Copilot CLI",
              "model": "The model set in GitHub Copilot CLI, or fixed by an organization setting",
              "runsOn": "to-prove",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's GitHub Copilot plan",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/copilot-cli-decider/start.ps1",
                "status": ".factory/work-types/copilot-cli-decider/status.ps1",
                "stop": ".factory/work-types/copilot-cli-decider/stop.ps1"
              },
              "needs": "copilot-cli",
              "measuredBy": [
                "SF-DECIDER-1"
              ]
            },
            {
              "key": "claude-security-layer-2-scan",
              "name": "Claude Security branch scan",
              "roles": [
                "layer-2-scan"
              ],
              "product": "Claude Security",
              "model": "Claude Opus 5.6",
              "runsOn": "owner-session",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "proven",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/claude-security-layer-2-scan/start.ps1",
                "status": ".factory/work-types/claude-security-layer-2-scan/status.ps1",
                "stop": ".factory/work-types/claude-security-layer-2-scan/stop.ps1"
              },
              "needs": "claude"
            },
            {
              "key": "claude-security-release-scan",
              "name": "Claude Security release scan",
              "roles": [
                "release-security-scan"
              ],
              "product": "Claude Security, at medium",
              "model": "Claude Opus 5.6",
              "runsOn": "owner-session",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The owner's Claude plan",
              "on": true,
              "proof": "proven",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/claude-security-release-scan/start.ps1",
                "status": ".factory/work-types/claude-security-release-scan/status.ps1",
                "stop": ".factory/work-types/claude-security-release-scan/stop.ps1"
              },
              "needs": "claude"
            },
            {
              "key": "code-scanning-release-scan",
              "name": "The target's code scanning",
              "roles": [
                "release-security-scan"
              ],
              "product": "GitHub code scanning",
              "model": "No model: the target's own code scanning tools",
              "runsOn": "github-hosted-runner",
              "canDo": [],
              "ciRunners": [],
              "paidBy": "The target's GitHub plan",
              "on": false,
              "proof": "to-prove",
              "ownerAcceptsUnproven": false,
              "scripts": {
                "start": ".factory/work-types/code-scanning-release-scan/start.ps1",
                "status": ".factory/work-types/code-scanning-release-scan/status.ps1",
                "stop": ".factory/work-types/code-scanning-release-scan/stop.ps1"
              },
              "needs": "none"
            }
          ]
        },
        "reason": null
      }
    }
  ]
};
