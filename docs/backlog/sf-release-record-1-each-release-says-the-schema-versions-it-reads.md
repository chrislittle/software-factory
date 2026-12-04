# SF-RELEASE-RECORD-1: each factory release carries a record of the schema versions that it writes and reads

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 81 | **SF-RELEASE-RECORD-1** | **Nothing in a factory release says which settings, registry and status comment versions it reads, so an update cannot tell if a target's files fit** |

## What is wrong

Design section 15, What a release holds. Today each reader holds its own
list of schema versions in its code: the settings reader reads version 2,
and the registry reader and the status comment reader each read versions 1
and 2. No document says this for a release. So:

- the update job cannot tell, before it changes a file, which version the
  new release needs;
- the check at the start of a run cannot name the versions that the release
  reads (SF-FACTORY-VERSION-CHECK-1);
- the app cannot say if an update from one version to another can start.

## What to build

- A schema `factory-release`, version 1, with a sample and an entry in
  `docs/schema-changes.md` (CLAUDE.md hard rule 1). The document holds:
  - the factory version x.y.z;
  - for each schema in `schemas/`: the version that the release writes, and
    each version that it reads;
  - the lowest factory version from which an update job can start;
  - the facts of the release, each one a count or a yes or no: the
    security fixes, the defect fixes, the new parts, the "After the
    update" steps, if a target needs a new install, and each tool choice
    that ends;
  - the same facts for each earlier release, back to that lowest version.
- The record is also a file of the GitHub release, so that the app can
  read it as a document and run no code of that release.
- The document is a file in the module folder, so that a module from the
  PowerShell Gallery holds it (SF-MODULE-PACKAGE-1).
- Each reader takes its list of versions from the record. The list is then
  written one time.
- The record holds no commit id: a commit cannot hold its own id. The pin
  holds the commit (design section 15, The pin).

## What it must prove

- A contract test: the sample passes the schema, and a record with no
  version, or with a schema that it does not name, is refused.
- A Pester test: for each schema in `schemas/`, the version that the record
  says the release writes is the `const` of that schema. A mutation check:
  a schema bump with no change to the record fails.
- A Pester test for each reader: the reader refuses a version that the
  record does not list, and reads each version that it lists. A mutation
  check for one reader: a version taken out of the record is then refused.
- A Pester test: the factory version in the record is the `ModuleVersion`
  of the manifest.
- The record's facts include the count of target files (in `.factory/`,
  `.github/` and the rule files) that the update changes. It is the same
  for every target, so the app reads it without running the newer release.
- A Pester test: the facts of the record and the newest change log entry
  agree, count by count. A mutation check: one more line in the change
  log with no change to the record fails.
