# SF-GALLERY-PUBLISH-1: the owner publishes the module to the PowerShell Gallery from his own PC

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: tools. Waits for the owner's PowerShell Gallery account.

> **Open board** | Waiting on the owner | 12 | **SF-GALLERY-PUBLISH-1** | **The module is not on the PowerShell Gallery, so the one install method does not work yet** |

## What it is

Design section 14.6. The one install method is
`Install-PSResource SoftwareFactory`. The module is published at each
release tag (SF-FACTORY-RELEASES-1).

**The threat.** A person or a workflow that gets the API key can publish a
bad module, and every owner who installs or updates the factory then runs
it. Any user with write access to a repository can read every repository
secret (https://docs.github.com/en/actions/reference/security/secure-use,
read 2026-11-29).

**The rule** (design section 14.6):

- The key is never a repository secret.
- The owner publishes from his own PC, with the key in his own keeping
  (docs/owner-actions.md, action 8). This item builds a tool,
  `tools/Publish-SfModule.ps1`, that checks the tag, the manifest version
  and a passed `CI result` on the tag's commit, then publishes. The key
  comes from an environment variable that the owner sets in his own
  session, never from a file. The publish call lives in the boundary folder
  (CLAUDE.md hard rule 2). The tool never prints, stores or logs the key.
- A release workflow with the key in an environment secret is a later
  change, and the owner's decision. It needs required reviewers (only in a
  public repository) and a tag rule (a public repository, or GitHub Pro or
  Team).
- The build session never holds the key.
- Whether the name `SoftwareFactory` is free on the PowerShell Gallery is
  not verified; this item reads it first.

## What it must prove

- `Install-PSResource SoftwareFactory` on a PC installs the version of the
  newest tag.
- Pester tests of the tool with the publish call mocked: a version that is
  not the tag's is refused; a tag whose `CI result` did not pass is refused;
  the key is never in the tool's output.
- No file in the repository names a PowerShell Gallery key or a repository
  secret for it: a search of `.github/` finds none.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", says what a release holds.
The module on the PowerShell Gallery is one of the four places with the
factory version. The tool of this item publishes only a version that has a
tag and a change log entry.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 10 (blocks v1): the one install method cannot ship. The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`), and the manifest has no GUID. The review orders the work: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2.

## Added 2026-12-24 (SF-MODULE-PACKAGE-1)

`tools/Build-SfModulePackage.ps1` makes the folder to publish. The publish
tool of this item uses that folder, never `src/SoftwareFactory`. The build
tool takes the files from the commit of the clone, so a change that no commit
holds is never in the folder. It prints the commit, and the publish tool
checks that it is the commit of the tag.

**The publish step must refuse a commit that is not on `origin/main`** (the
security pass of SF-MODULE-PACKAGE-1). The build tool only prints the commit.
A package from another branch would hold code that no review merged. The
publish tool fetches `origin/main` first, and it refuses when git cannot say.
A test and a mutation check hold this refusal.

Two more proofs:

- The installed module has each file of the package, with the same bytes,
  the mark `factory-package.txt` too. How the PowerShell Gallery treats
  these files is not verified.
- `Import-Module SoftwareFactory`, `Start-SfApp -Demo` and a read of
  `docs/agent-guide.md` work from the installed folder.
