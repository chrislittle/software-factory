# SF-DONE-MEANS-MARKUP-1: a sentence of what "done" means can hold Markdown or HTML

**OPEN.** Filed 2026-12-25 by SF-DONE-MEANS-INTAKE-1. Kind: design and code.

> **Open board** | Open work | 151 | **SF-DONE-MEANS-MARKUP-1** | **A sentence of what "done" means can hold Markdown or an HTML tag, so the status comment can look different from its text** |

## What is wrong

Design section 4, What "done" means. `Test-SfDoneMeansSentence` refuses a line
break, a comment marker, `@`, an issue reference (`#12`, `GH-12`, or a path such
as `/issues/12`, `/pull/12` or `/discussions/12`), a link (`://`, `www.` or
`](`), a full commit ID of 40 characters and an HTML character code. It does not
refuse other Markdown or an HTML tag, such as `<details>` or
`<a href="//example.com">`. The status comment shows each sentence in its plain
lines, outside a code block.

These forms also pass, because a normal sentence can hold them:

- a short commit ID, such as `0a1b2c3`: a plain number can have the same form;
- a host name with no `www.`, such as `example.com/x`;
- a path to a commit with a short ID, such as `contoso/target/commit/0a1b2c3`.

What GitHub makes of each one is not verified.

The description of a sentence in `schemas/job-status.schema.json` names only
the old rules: a control character, a comment marker and more than 25 words.
SF-DONE-MEANS-INTAKE-1 did not change that file, because each change of a schema
gets a new version, and open pull requests change the same file.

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
- For each form in the list above: the design says that it passes or that it is
  refused, and a Pester test holds that.
- The description in the `job-status` schema names the rules of the code, or
  names the function that holds them. It goes in with the next version of that
  schema.
- A mutation of each rule, caught.
