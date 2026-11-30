# SF-JSON-LIST-READ-1: a reader takes a JSON list with one object in it as that object

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Open work | 62 | **SF-JSON-LIST-READ-1** | **A document wrapped in a list of one can read as the document itself** |

## What it is

`'[{"a":1}]' | ConvertFrom-Json -AsHashtable` gives the one object, not a
list (PowerShell 7.6, seen in the tests of SF-WORKTYPE-SCRIPTS-1). The
registry reader (`ConvertFrom-SfWorkTypeRegistry`) and the status comment
reader (`ConvertFrom-SfStatusComment`) parse this way. For a document of
the newest version they then check the text itself against the schema, and
the schema refuses a list. For a version 1 document they write the parsed
object again as version 2 and check that text, so a list of one version 1
document can pass. Other readers in `src/SoftwareFactory` are not checked
yet. The result reader of SF-WORKTYPE-SCRIPTS-1 parses with `-NoEnumerate`.

No writer of the factory makes such a list. The registry is the owner's
file, and a status comment counts only from a coordinator source.

## What it must prove

- A test for each reader of a stored document: a list with one valid
  document in it is Not known, for each schema version the reader takes.
- The fix in each reader that fails that test, with a mutation check.
