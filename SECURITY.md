# Security policy

This page says how to report a security defect in the Software Factory.

## Never put a secret in public

- **Never put a secret in an issue**, a pull request, a comment or a log. A secret is a token, a private key, a password or a connection string.
- If a secret of yours is already public, revoke it first. Then report it.
- Never put the details of a security defect in a public issue.

## Report a security defect

Use the private report form of GitHub:

1. Open the main page of this repository on GitHub.
2. Click the **Security and quality** tab.
3. Click **Report a vulnerability**.
4. Fill in the form. Put no secret in it.
5. Click **Submit report**.

The form is there only while the owner of this repository has private vulnerability reporting on.

If you do not see **Report a vulnerability**, open an issue.
Say only that you want to report a security defect in private.
Give no details of the defect in the issue.
Wait for the owner to give you a private place for the details. The owner can open a draft security advisory and add you to it.
Send the details only there.

GitHub's documentation gives these routes:
[Privately reporting a security vulnerability](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately),
[Creating a repository security advisory](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/create-repository-advisory) and
[Adding a collaborator to a repository security advisory](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/add-collaborators) (the source of each page was read 2026-12-24; the live pages were not opened).

## What to put in the report

- The commit that you used.
- The file, the command or the screen with the defect.
- The steps that show the defect.
- What a person can do with it.

## Which versions get a fix

The factory has no releases yet. A fix goes to `main` only.

A defect in the software of a target repository is not a defect of the factory. Report it to the owner of that repository.
