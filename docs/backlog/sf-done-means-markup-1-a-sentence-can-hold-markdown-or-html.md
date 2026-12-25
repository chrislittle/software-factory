# SF-DONE-MEANS-MARKUP-1: a sentence of what "done" means can hold Markdown or HTML

**OPEN.** Filed 2026-12-25 by SF-DONE-MEANS-INTAKE-1. Kind: design and code.

> **Open board** | Open work | 151 | **SF-DONE-MEANS-MARKUP-1** | **A sentence of what "done" means can hold Markdown or an HTML tag, so the status comment can look different from its text** |

## What is wrong

Design section 4, What "done" means. `Test-SfDoneMeansSentence` refuses a line
break, a comment marker, `@`, an issue reference, a link and an HTML character
code. It does not refuse other Markdown or an HTML tag, such as `<details>` or
an image. The status comment shows each sentence in its plain lines, outside a
code block.

The decider writes the sentences from an item file that anybody with write
access can change. So a sentence can possibly change how the status comment
looks, or hide a part of it from the owner. This is not measured on GitHub.

It moves no job. The coordinator reads the json block and not the plain lines,
and the start record gives a sentence as a numbered line.

## What it must prove

- The design says which characters a sentence can hold, or how the status
  comment shows a sentence so that GitHub does not read it as Markdown. The
  source is a page of the GitHub documentation with its date, or a measurement
  in the sandbox.
- A Pester test: a sentence with `<details>`, an image and a table row shows
  as its text, or it is refused with a reason.
- A Pester test: a normal sentence that names a file, a function or a value in
  code marks still passes.
- A mutation of each rule, caught.
