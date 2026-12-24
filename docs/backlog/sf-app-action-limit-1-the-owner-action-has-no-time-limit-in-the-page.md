# SF-APP-ACTION-LIMIT-1: the owner action has no time limit in the page

**OPEN.** Filed 2026-12-14 by SF-APP-FIRST-LOAD-1. Kind: code.

> **Open board** | Open work | 124 | **SF-APP-ACTION-LIMIT-1** | **The Pause part can wait for ever when Start-SfApp does not answer an owner action** |

## What is wrong

SF-APP-FIRST-LOAD-1 gave every read that the page fetches a time limit of
130 seconds (`READ_LIMIT` in `src/app/external/data.js`). The owner action
is a write, so that item did not change it. `sendOwnerAction` makes its
fetch with no time limit.

Start-SfApp stops each request at 120 seconds (design section 11, The local
server). If the connection stays open and no answer comes, the Pause part
keeps the words "Start-SfApp writes to GitHub. The answer comes here." The
owner does not know if the factory is paused.

SF-APP-PAUSE-STATE-1 (2026-12-24) limits one effect only: a write with no
answer makes the answers of later actions Not known for at most 250 seconds.

## What it must prove

- A node test gives `sendOwnerAction` a fetch that does not answer. At the
  limit, the answer is Not known with `SERVER.actionNoAnswer`, never
  "refused" and never done. The fetch is stopped.
- An answer that comes after the limit does not change the Pause part.
- A mutation that removes the limit makes the test fail, not hang.
