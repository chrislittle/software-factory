# SF-SIGNING-1: the factory's releases are signed with a code signing certificate

**OPEN.** Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: release. Put off by the owner until a job goes through the sandbox (SF-FLOWS-1).

> **Open board** | Assessed and recorded, not wanted yet | 10 | **SF-SIGNING-1** | **The factory's scripts are not signed, so a computer that runs signed scripts only refuses them; one route is measured, and the owner put it off** |

## What it is

The owner's words: "we can't have unsigned things right? that will be
blocked by some places & orgs." PowerShell's AllSigned policy needs "all
scripts and configuration files be signed by a trusted publisher"
(https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies,
read 2026-12-10). The default policy on Windows, RemoteSigned, needs a
signature only on scripts "downloaded from the internet". Whether a
PowerShell Gallery install counts as downloaded is not stated on that page.
SF-INSTALL-CLEAN-PC-1 measures it.

The owner said on 2026-12-10: "lets finish the software factory first
before we do this. its possible this project fails honestly." So this item
waits until SF-FLOWS-1 is done.

## The routes, read 2026-12-10

| Route | Cost | PowerShell files | Limits |
|---|---|---|---|
| Azure Artifact Signing (formerly Trusted Signing), Basic | 9.99 USD a month, 5,000 signatures (Azure retail price list) | SignTool signs `.ps1` (https://learn.microsoft.com/en-us/azure/artifact-signing/faq) | A paid subscription, not "free, trial, or sponsored". An individual must be in the United States or Canada, with a billing account of the type Individual. The certificate shows the owner's legal name. Certificates last three days, so each signature needs a timestamp. |
| SignPath Foundation | No charge for open source projects (https://signpath.org/) | Its file list names `.ps1`, `.psm1` and `psd1` (https://docs.signpath.io/artifact-configuration/reference) | SignPath chooses which projects to take. The project must have a release first. The certificate names SignPath Foundation. Each release needs a manual approval. |
| Certum Open Source Code Signing | 89 USD (https://certum.store/open-source-code-signing.html) | Not stated | A physical card and reader, so CI cannot sign. |

## The measurement (2026-12-10)

The owner said "Yes, try it". The maintainer made one Basic Artifact
Signing account in the owner's Visual Studio Enterprise subscription. That
subscription runs on a monthly credit with its spending limit on. Azure
created the account with no error. So Azure accepts that credit
subscription at create time. The first charge against the credit was not
seen. The owner's billing accounts read as the type Individual.

Microsoft's page on the credit says it is "intended for development and
testing workloads only". Whether signing public releases fits that is Not
known.

The owner then said "lets cleanup". The maintainer deleted the resource
group with the account in it, and unregistered the signing provider, on the
same day.

## What it must prove

- The owner's choice of route, written in `docs/design.md` section 12.
- A release workflow signs every `.ps1`, `.psm1` and `.psd1` file with a
  timestamp, and a test fails when a file of the release has no signature.
- On a clean Windows PC with the AllSigned policy, the signed module loads
  (SF-INSTALL-CLEAN-PC-1).
