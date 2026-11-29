# SF-GUARD-1: the guard refuses any job move without its proof for the exact commit

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 10 | **SF-GUARD-1** | **Nothing yet refuses a merge without proof for the exact commit** |

## What it is

Design section 5, "Merging", and CLAUDE.md hard rule 12. The guard is the
gate, whatever branch rules the target's GitHub plan enforces. Whether a plan
enforces branch rules on a private repository is not verified. It is plain tested code with no external call: it takes the proof as a
document (schema `guard-decision`, hard rule 1) and answers allow or refuse,
with each reason.

For a merge it checks, for the exact head commit:

- `CI result` passed on that commit;
- the review said SHIP on that commit, with the security pass where the
  settings file says a path is risky, and the layer-2 scan record where needed;
- main is merged into the branch;
- nothing on the job waits for the owner;
- the factory is not paused;
- main itself is green;
- the item is in the version being worked on, or has no version (section 8);
- merging is not stopped for a release (between the release security scan and
  the Release press).

A proof that is missing or could not be read is unknown, and unknown refuses
(hard rule 13). The decision names the commit id; the merge call must carry
that id.

## What it must prove

- One Pester test for each refusal above, and one for the allow, built with
  data that can disagree (two commits, an old SHIP on the earlier one).
- One mutation for each refusal: removing it makes its test fail.
- A proof for another commit than the head refuses.
- An unknown proof (CI status not readable) refuses, and the reason says
  "Not known", never "failed".
- The schema `guard-decision` with a sample, and a contract test.
