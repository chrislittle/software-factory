# SF-SETTINGS-4: the bootstrap has no source yet for the settings that have no default

**OPEN.** Filed 2026-11-28 by SF-SETTINGS-1. Kind: code.

> **Open board** | Open work | 52 | **SF-SETTINGS-4** | **The bootstrap cannot yet write a settings file the reader accepts, because some settings have no default** |

## What it is

Design section 9 (changed by SF-SETTINGS-1): a setting has a default only where
the design names one. The other settings are required in `target-settings`
v1, and the bootstrap (SF-BOOTSTRAP-1, design section 13) must write each one
into `.factory/settings.json`:

- read from the target: the CI runners (the `runs-on` names of its
  workflows) and the release workflow;
- made by the bootstrap, when the coordinator is the routine: the lock issue
  (one issue for each target; design section 5), and its number;
- asked of the owner in Your actions: whether the factory merges by itself,
  the spend limits, the paid tests, the risky paths and the layer-2 scan
  paths, the trusted sources (the logins and GitHub Apps of the coordinator,
  the reviewers and the layer-2 scan record), and the Azure region when the
  coordinator or the merge call is the Azure Functions app.

SF-BOOTSTRAP-1 says the file comes "from what step 1 read and the defaults",
which does not cover these.

## What it must prove

- Pester tests of the pure plan: from a planted target (with workflows, with
  none), the plan names each required setting and where its value comes
  from; a setting with no source stops the plan and names the setting.
- The file the bootstrap writes is accepted by `Read-SfTargetSettings`
  (a test reads the planned file with the real reader).
- The lock issue is made once: a second run finds it and makes no second
  issue.
- In the sandbox: the bootstrap pull request holds a settings file the
  reader accepts.
