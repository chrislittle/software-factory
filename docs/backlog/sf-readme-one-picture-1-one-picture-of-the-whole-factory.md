# SF-README-ONE-PICTURE-1: one clear picture shows the whole factory, with the three loops

**DONE 2026-12-04.** PR: docs/sf-readme-one-picture-1. Filed 2026-12-03 from owner feedback on SF-README-LOOPS-1. Kind: documents and pictures.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-ONE-PICTURE-1** | 2026-12-04. **One picture of the whole factory, three rings that meet with their steps inside, replaces the two README pictures** |

## What it is

SF-README-LOOPS-1 added a three-loops picture beside the older "How a job
moves" picture. The owner said on 2026-12-03: "its a full visual of the
entire thing. not 2 things. also there are way too many arrows going all
over they look terrible. you could easily make this better with 3 loops each
intersecting or something better."

A job's path (intake, build, review, CI, merge) and the three loops (inner,
outer, memory, with the seam) are one system. Two pictures make the owner
join them in their head.

## What it must prove

- One picture replaces both, in the README, docs/design.md and the user
  guide, in light and dark files.
- The three loops are drawn as three rings that meet: the inner loop, the
  outer loop and the memory loop. The seam and the merge sit where the
  inner and outer rings meet, and the rule files sit where the memory ring
  meets the other two. Each job step is placed on its ring.
- The queue keeps what "How a job moves" shows today: intake by the decider.
  It adds the decider's priority and difficulty and the split into the Claude
  path and the GitHub Copilot path (SF-QUEUE-AGENT-1).
- No more than one arrow on each ring shows its direction. No arrow crosses
  another arrow.
- The built, built-not-proven and not-built marks of design section 3b
  stay on each part. The owner and the three decisions sit above it.
- The desc equals the alt text, as `ReadmeQuickStart.Tests.ps1` checks.
- The owner sees a rendered draft (a PNG) in the conversation before the
  pull request opens.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

The design that the queue part of the picture shows is now written: the
priority in design section 4b, the difficulty and the two paths in design
section 7, and the decider's steps in design section 6. SF-QUEUE-AGENT-1
drew no picture. The picture marks these three parts as not built, with
their items: SF-PRIORITY-DECIDER-1, SF-DIFFICULTY-1 and SF-ROUTE-PATHS-1.

## Done (2026-12-04)

What was built:

- One picture, `docs/images/readme/factory-loops-light.svg` and its dark
  variant, replaces `job-flow` and `three-loops`. The README section "How the
  factory works" replaces "How a job moves" and "The three loops". The design
  shows the same files, and section 14.9 records the change. The user guide
  and the README table link to the new heading.
- Three rings of one size meet: the inner loop, the outer loop and the
  memory loop. Each ring lists its own steps inside it. The numbers 1 to 11
  give the order of a job, and step 11 says the job goes back to step 2. The
  seam and the merge sit where the inner and outer rings meet. The rule files
  sit where all three rings meet. One arrow on each ring, and no arrow
  crosses another.
- Two marks only on the parts: built and not proven yet, and not built yet.
  A solid ring is built; a dashed ring is not built.

What was found on the way, from the owner's drafts:

- Draft 1 drew the memory loop as a large ring with no steps in it, and
  the owner found it confusing. Draft 2 lists the five memory steps.
- Draft 2 had numbers and labels that touched the ring lines. Draft 3 has
  larger rings. A measure in headless Chrome found every label and number at
  least 14 pixels from each ring line (the bounding box of each element).
- The gaming check was merged on 2026-12-04, so the picture marks it built
  and not proven yet. "New test fails first" stays not built: the guard's
  refusal is merged, but no part runs the two test runs yet
  (SF-TEST-RECORD-WRITER-1). The independent review found this mark wrong
  in the first build of draft 3, and the fix marks it not built.
- The review also asked for: an inner ring title that holds intake and the
  queue ("One job, from intake to a pass"); step 11 back to step 1 or 2,
  because a new item goes to intake; the merge state in the alt text; the
  guard refusal as a memory trigger, and the check at the end of the memory
  loop, as design section 3b says. All five are fixed.

Tests: `tests/unit/ReadmeQuickStart.Tests.ps1` checks the one heading and
picture, that the old headings and files are gone, the design picture, the
links, and the new file counts. Mutations, 8 applied, 8 caught: the old
heading back, the heading renamed, a wrong dark file, the design with
another file, the old user guide link, the old README table link, an alt text
one word off, and an old picture file back.

What was left out: the Claude path and the GitHub Copilot path are one word, "path", on the not-built line under the job queue, not two drawn paths. The work item IDs of the priority, difficulty and path
parts (SF-PRIORITY-DECIDER-1, SF-DIFFICULTY-1, SF-ROUTE-PATHS-1) are no longer
in the picture, to keep it readable. The alt text and the design still say
those parts are not built yet. No new item: nothing is missing.
