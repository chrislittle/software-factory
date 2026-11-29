# SF-BOOTSTRAP-VOUCH-2: the bootstrap names the commit it checked when it asks the owner to merge, and filters every name it prints

**OPEN.** Filed 2026-11-29 by SF-BOOTSTRAP-1. Kind: code.

> **Open board** | Open work | 30 | **SF-BOOTSTRAP-VOUCH-2** | **The bootstrap's merge request does not name the commit it checked** |

## What is wrong

The security pass of SF-BOOTSTRAP-1 (notes, Low):

- The bootstrap vouches for its pull request as it is when it reads it. A push
  made later is not checked, and the line "Merge the bootstrap pull request
  #N" does not give the commit id, so the owner cannot see that the head he
  merges is the one checked.
- File paths read from a pull request or the target, and the import sources,
  reach the terminal without the control-character filter that issue titles
  now get.

## What it must prove

- The merge line names the commit id the bootstrap checked, and says to merge
  only when GitHub shows that commit as the head (test).
- Every name the bootstrap prints from GitHub goes through the same filter
  (test with a control character in a path and in an import source).