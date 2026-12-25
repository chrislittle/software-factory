# SF-PC-WORKER-FOLDER-NO-NAMES-1: a worker folder whose files give no names stays for ever

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 157 | **SF-PC-WORKER-FOLDER-NO-NAMES-1** | **A folder in the worker root with no names that can be read stays until a person deletes it, and the report does not say which one** |

## What is wrong

The clean-up deletes only a folder that `worker-folder.json` proves is one of
the factory's (`Read-SfPcWorkerFolderFile`). A folder with no such file, or
with a file that cannot be read, stays: doubt keeps the folder. Two kinds are
known: a folder from before SF-PC-WORKER-PATH-1, and one that a worker
changed. It can hold a full clone. Each run reports only a count, so the owner
does not know which folder to look at.

An empty folder stays too, and no line counts it: a job folder, or a worker
folder with no `-old-` name. A run that stops between two steps can leave one:
the start just after it made the folder, or the delete just before it deletes
the job folder. It takes almost no space.

## What it must prove

- The report gives the owner the place of each such folder, in few words, and
  says that the owner can delete it when no worker runs. A name in that line
  comes from the PC, so it is only shown when its form is safe. A test.
- The command still deletes no such folder by itself. A test.
- The item says what the command does with an empty job folder or worker
  folder, and why no start can use it at that moment. A test.
- The line does not fill the report when there are many. A test.
- A mutation check for each rule.
