# SF-LOOPS-SOURCE-LINK-1: design section 3b names its source by publisher and date, and cannot hold the page's full address

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design and code.

> **Open board** | Open work | 109 | **SF-LOOPS-SOURCE-LINK-1** | **The design cannot give the full address of the post that its three loops come from, because the factory words gate refuses a word in that address** |

## What is wrong

Design section 3b takes its structure and its terms from one engineering
post by Anthropic, published 2026-11-25 and read 2026-12-03. CLAUDE.md hard
rule 14 asks for the page and the date it was read. The last part of the
page's address, and the title of the post, hold a word that
`tests/unit/FactoryWords.Tests.ps1` refuses in every tracked file (the first
entry of `tests/fixtures/factory-words.json`). That gate is right for the
factory's own sentences: the word came from an earlier project's product.

So section 3b gives the publisher, the site (`https://www.anthropic.com/research`),
the two dates and the subject. A reader can find the page, but cannot follow
a link to it. SF-LOOPS-DESIGN-1 did not change the gate: a documents-only
change must not make a gate weaker.

## The choices

1. Keep it as it is: the source is named by publisher, site and dates.
2. Let the gate pass one exact address, as a planted exception with its own
   test, so that the word stays refused everywhere else.

The recommendation is choice 2. It is a change to a gate, so it gets the
independent review.

## What it must prove

- If choice 2: a test that the gate passes that one exact address, and
  still finds the word in the same file one line below it. One mutation:
  with the exception made wider (any address), the test fails.
- `docs/design.md` section 3b then holds the full address, with the date
  read.
- If choice 1: this item closes with the decision written in section 3b.
