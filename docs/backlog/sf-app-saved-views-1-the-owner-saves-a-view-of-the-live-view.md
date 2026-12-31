# SF-APP-SAVED-VIEWS-1: the owner saves a view of the Live view's filters

**DONE 2026-12-31.** PR: feat/sf-app-design-a-1-the-app-gets-the-approved-design. Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-SAVED-VIEWS-1** | 2026-12-31. **Not built: the design that the owner approved has no filters, so there is no view to save** |

## What it is

The approved mock-up has "Save this view" beside the View list of the Live
view's filter bar. A saved view keeps the filters under a name. SF-APP-MOCKUP-1
built the View list with the fixed views (All jobs, Waits for you, Problems,
Sent back, Risky paths) and left saving out.

A saved view is a convenience of one browser. It can live in the browser's
local storage of the page, which `Start-SfApp` serves on a new port each run,
so a saved view is lost at the next start unless the port is fixed. Whether
the owner wants it is open.

The mock-up's Group and Version filters need data the snapshot does not hold:
the version is SF-APP-VERSIONS-DATA-1, and a group is not a factory noun yet.

## What it must prove

- node tests: a saved view keeps and gives back the same filters, a name is
  required, and Cancel and Escape close the name field (hard rule 10).
- A blocked browser storage keeps the view for the visit only, with no error.

## Done (2026-12-31)

Nothing was built. Design A, which the owner approved on 2026-12-31, has no
filter bar. The groups of Jobs and the field Find a job take its place
(SF-APP-DESIGN-A-1), so there is no set of filters to save.
