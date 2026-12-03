# SF-README-LOOPS-1: the README and the user guide show the three loops and the owner's role

**DONE 2026-12-03.** PR: docs/sf-readme-loops-1. Filed 2026-12-03 after SF-LOOPS-DESIGN-1. Kind: documents, with one test.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-LOOPS-1** | 2026-12-03. **The README and the user guide now show the three loops, what is built in each, and the owner's three decisions** |

## What was wrong

SF-LOOPS-DESIGN-1 changed the design: section 3b has the inner loop, the
seam, the outer loop and the memory loop, and the owner's role at the end
state. The README pictures and the user guide still showed the old model:

- The banner and the first paragraph said "A person approves what matters".
  A reader can take that as an approval of code. The design says that no
  person reads code at the seam.
- "How a job moves" had no loop name, and it ended at the merge.
- No picture showed the outer loop, the memory loop, or what is built in
  each.
- The Supported tools picture and its alt text said "Anthropics cloud",
  with no apostrophe.
- The user guide said nothing about the loops or the owner's three
  decisions. Its word list said that the decider answers judgement
  questions. In the design, a judgement question is a question that only
  the owner can answer.

## What it must prove

- The README has a section "The three loops" next to "How a job moves",
  with a picture in a light and a dark variant.
- Each part of the picture is marked "built, not proven yet" or "not built
  yet", as the table "What is built" of design section 3b says. No part is
  marked built that the table does not say is built.
- The alt text of each README picture is the desc text of both of its
  files. A test holds this.
- The banner, the README text and the user guide say the owner's role: three
  decisions, and no review of code. Each decision is marked not built yet.
- No file says "Anthropics".

## Done (2026-12-03)

**What changed.**

- A new README picture, `docs/images/readme/three-loops-light.svg` and
  `three-loops-dark.svg`, in the style of the other README pictures. The
  first drawing had boxes in rows. The owner said that its loops were not
  loops, so the picture was drawn again: the owner above a bracket over the
  frame "Software Factory"; the sources and the job queue on the left; the
  inner loop as a circle of Build, Fix and Check, with the rule files in its
  centre; the seam as a diamond; a green arrow to "Merged to main"; the
  outer loop as a long line around the bottom, back to the sources; and the
  memory loop as two lines to the rule files. The structure is that of the
  picture in the post. The drawing, the words and the colours are the
  factory's own. Its marks, from the table "What is built" of design
  section 3b:

  | Part of the picture | Mark |
  |---|---|
  | Inner loop: Build, Fix, Check, and "Checks fail" back to Build (a builder works on one job until its verifiers pass) | built, not proven yet |
  | Build: the builder reads what "done" means | not built yet |
  | Check: a proof that the new test fails before and passes after | not built yet |
  | Seam: reviewers, `CI result`, guard | built, not proven yet |
  | Seam: the gaming check, the weak test check | not built yet |
  | The line from the seam back into the inner loop (a fix verdict, or a failed `CI result`) | built, not proven yet (a solid line) |
  | Merged to main: the guard checks every proof, and the owner runs the merge command | built, not proven yet |
  | The guard refuses every merge while `main` is not green | built, not proven yet |
  | Outer loop: its line, the feedback sources, the decider's sorting, the source "Feedback" | not built yet (dashed) |
  | Memory loop: its two lines to the rule files | not built yet (dashed) |
  | Intake: the lines from the sources into the job queue | not built yet (dashed). Section 3b does not say that intake is built, and SF-INTAKE-1 is open. |
  | The owner's three decisions | not built yet |
  | The rule files, the job queue, the source "Backlog items" | no mark: section 3b gives them no state |

- `docs/design.md`: the Mermaid flowchart of the three loops was not drawn
  as loops. The design now shows the same SVG picture, and section 14.9
  says why this one picture is not a Mermaid diagram.

  Nothing in the picture is marked "proven". Section 3b says that
  SF-FLOWS-1 proves the inner loop and the seam end to end, and that item
  is open.
- A new README section, "The three loops", after "How a job moves": the
  picture, the source (publisher, site and the two dates, as section 3b
  gives them), one line for each loop, the four checks that the seam with
  no person needs, and "Your role" with the three decisions.
- The "How a job moves" picture (light and dark) and its alt text: step 2
  has the name "Inner loop", steps 3, 4 and 5 have the name "Seam", and a
  dashed line goes from the merge back to the builder, marked "Outer loop,
  not built yet". Every earlier fact is still there.
- The banner (light and dark), its alt text and the first paragraph: "A
  person approves what matters" is now "You answer the judgement questions.
  You never review code." The README has one more sentence with "approves":
  the owner approves a workflow run for a pull request from an outside
  fork. That is an approval of a run on GitHub, not of code, so it stays.
- "Anthropics cloud" is "Anthropic's cloud" in the README alt text and in
  the desc of both tools pictures. No test forbids the apostrophe: the alt
  text is in double quotes, and an apostrophe is valid XML text.
- `docs/user-guide.md`: a new section 11, "The three loops and your three
  decisions", with a link to the README picture. The guide's pictures come
  from the demo, and its test allows only a PNG file of `docs/images/guide`,
  so the guide links the picture and does not show it. The word list has
  the true meaning of "Decider", and three new words. One example in "Do
  Your actions" asked the owner to read the pull request; it now names the
  reviewer's findings.
- `docs/architecture.md`: section 2 names the loop of each move and says
  that the outer loop and the memory loop are not built. Section 7 lists
  the new items that are not built. Its pictures did not change: they show
  only what is built.

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1` has a new block, "README
pictures: the alt text is the text of the picture", with 11 tests. The
picture check of the architecture document takes the folder as a parameter,
so the README pictures use the same check.

- Each of the 8 files of `docs/images/readme` is shown, in a light and a
  dark variant, and each alt text is the desc text of both files.
- "The three loops" is a heading between "How a job moves" and "Supported
  tools", and its section shows the new picture.
- The design shows the same picture, and its alt text is the desc text of
  both files.
- Four planted picture problems are found in the README folder, and a
  planted good picture passes.
- Each picture file is valid XML, has a title, and names no outside font,
  image or script.
- The light and the dark variant of a picture have the same text.
- No README text and no README picture has a company name with an "s" and
  no apostrophe.

Before the change, 4 of the new tests failed for the right reason: 6
picture files and not 8, no heading "The three loops", 3 light pictures and
not 4, and "Anthropics" found.

**Mutation checks: 8 applied, 8 caught.**

1. The folder parameter of the picture check is ignored (the check reads
   `images/architecture` always): caught.
2. One word removed from the README alt text of the new picture: caught.
3. One word changed in the desc of the dark job-flow picture only: caught.
4. One visible line changed in the dark three-loops picture only: caught
   by "the same text".
5. The README heading "The three loops" renamed: caught.
6. "Anthropic's cloud" put back to "Anthropics cloud" in the README:
   caught.
7. An end tag removed from the light banner picture: caught by "valid XML".
8. Words removed from the alt text of the picture in `docs/design.md`:
   caught.

**Found on the way.**

- SF-README-CLOUD-BUILDER-1 said in its Done section that
  `ReadmeQuickStart.Tests.ps1` held the alt text and the desc text of a
  README picture to one text. No test did that for the README: the check
  read only `docs/images/architecture`. This item adds the check.
- The user guide gives the owner tasks that need a programmer, for example
  "Merge `main` into the branch". Filed as SF-GUIDE-OWNER-TASKS-1.

**Not a documents-only change.** The branch changes one test file, so it
gets the independent review. It touches no risky path.
