function Get-SfTargetSettingsField {
    <#
    .SYNOPSIS
        The fields of the target settings file, schema target-settings v1, as
        the reader checks them.
    .DESCRIPTION
        One entry for each field: its name, its kind, whether it is required,
        its default (only where docs/design.md names one), and the plain words
        a refusal uses for it. schemas/target-settings.schema.json says the
        same thing for other readers; tests/unit/Settings.Tests.ps1 compares
        the two, field by field, so neither can change alone.

        Kinds: object, objects (a list of objects), integer, number, boolean,
        string, enum, strings (a list of texts), globs (a list of path
        patterns).
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param()

    # A path pattern uses / between folders and does not start with /. A
    # backslash is refused: on a Windows checkout it would look right and match
    # nothing GitHub reports.
    $globPattern = '^[^/\\][^\\]*$'

    # Design section 8: the first defaults of the version limits.
    $limits = {
        param([string]$Kind, [int]$Must)
        @(
            @{ Name = 'mustItems'; Kind = 'integer'; Min = 0; Required = $false; Default = $Must; Words = "the Must items of a $Kind version" }
            @{ Name = 'paidTestItems'; Kind = 'integer'; Min = 0; Required = $false; Default = 1; Words = "the items of a $Kind version that owe a paid test" }
            @{ Name = 'securityPassItems'; Kind = 'integer'; Min = 0; Required = $false; Default = 4; Words = "the items of a $Kind version that need a security pass" }
            @{ Name = 'mustItemsInOneArea'; Kind = 'integer'; Min = 0; Required = $false; Default = 3; Words = "the Must items of one area in a $Kind version" }
        )
    }

    @(
        @{ Name = 'risk'; Kind = 'object'; Required = $true; Words = 'the risky paths'; Fields = @(
                @{ Name = 'securityPassPaths'; Kind = 'globs'; Pattern = $globPattern; Required = $true; Words = 'the paths that need the security pass' }
                @{ Name = 'layer2ScanPaths'; Kind = 'globs'; Pattern = $globPattern; Required = $true; Words = 'the paths that need the layer-2 scan' }
            )
        }
        @{ Name = 'versionLimits'; Kind = 'object'; Required = $false; Words = 'the version limits'; Fields = @(
                @{ Name = 'patch'; Kind = 'object'; Required = $false; Words = 'the limits of a patch version'; Fields = (& $limits 'patch' 15) }
                @{ Name = 'minor'; Kind = 'object'; Required = $false; Words = 'the limits of a minor version'; Fields = (& $limits 'minor' 30) }
            )
        }
        @{ Name = 'paidTests'; Kind = 'objects'; Required = $true; Words = 'the paid tests'; Fields = @(
                @{ Name = 'name'; Kind = 'string'; Required = $true; Words = 'the name of a paid test' }
                @{ Name = 'what'; Kind = 'string'; Required = $true; Words = 'what a paid test does' }
            )
        }
        @{ Name = 'ciRunners'; Kind = 'strings'; MinItems = 1; Required = $true; Words = 'the CI runners' }
        @{ Name = 'release'; Kind = 'object'; Required = $true; Words = 'the release steps'; Fields = @(
                @{ Name = 'workflow'; Kind = 'string'; Required = $true; Words = 'the release workflow' }
                # Design section 9: a target with one repository names no
                # second repository and no later steps.
                @{ Name = 'publicRepository'; Kind = 'string'; Pattern = '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$'; Form = '<owner>/<name>'; Nullable = $true; Required = $false; Default = $null; Words = 'the public repository' }
                @{ Name = 'laterSteps'; Kind = 'objects'; Required = $false; Default = @(); Words = 'the later release steps'; Fields = @(
                        @{ Name = 'what'; Kind = 'string'; Required = $true; Words = 'what a later release step does' }
                        @{ Name = 'workflow'; Kind = 'string'; Nullable = $true; Required = $true; Words = 'the workflow of a later release step' }
                        @{ Name = 'repository'; Kind = 'enum'; Values = @('target', 'public'); Required = $true; Words = 'the repository of a later release step' }
                        @{ Name = 'startedBy'; Kind = 'enum'; Values = @('owner', 'factory', 'event'); Required = $true; Words = 'who starts a later release step' }
                    )
                }
            )
        }
        # Design section 4b: one builder slot kept for later versions.
        @{ Name = 'laterVersionBuilderShare'; Kind = 'integer'; Min = 0; Required = $false; Default = 1; Words = 'the builder slots kept for later versions' }
        # Design section 12: the owner decides. No default: a guess either way
        # is wrong for somebody.
        @{ Name = 'factoryMergesByItself'; Kind = 'boolean'; Required = $true; Words = 'whether the factory merges by itself' }
        @{ Name = 'spendLimits'; Kind = 'object'; Required = $true; Words = 'the spend limits'; Fields = @(
                @{ Name = 'azureUsdPerMonth'; Kind = 'number'; Min = 0; Required = $true; Words = 'the Azure spend limit' }
                @{ Name = 'claudeApiUsdPerMonth'; Kind = 'number'; Min = 0; Required = $true; Words = 'the Claude API spend limit' }
                @{ Name = 'paidReviewsPerMonth'; Kind = 'integer'; Min = 0; Required = $true; Words = 'the paid reviews limit' }
                @{ Name = 'routineRunsPerHour'; Kind = 'integer'; Min = 0; Required = $true; Words = 'the routine runs limit' }
                @{ Name = 'paidTestUsdPerMonth'; Kind = 'number'; Min = 0; Required = $true; Words = 'the paid test spend limit' }
            )
        }
        # Design section 3a: each default is the choice version 1 proves first.
        @{ Name = 'roles'; Kind = 'object'; Required = $false; Words = 'the tool for each role'; Fields = @(
                @{ Name = 'coordinator'; Kind = 'enum'; Values = @('claude-routines', 'azure-functions'); Required = $false; Default = 'claude-routines'; Words = 'the tool of the coordinator' }
                @{ Name = 'decider'; Kind = 'enum'; Values = @('claude-routine', 'claude-api', 'copilot-cli'); Required = $false; Default = 'claude-routine'; Words = 'the tool of the decider' }
                @{ Name = 'reviewer'; Kind = 'enum'; Values = @('claude', 'copilot-code-review', 'copilot-cli'); Required = $false; Default = 'claude'; Words = 'the tool of the reviewer' }
                @{ Name = 'securityReviewer'; Kind = 'enum'; Values = @('claude', 'copilot-cli', 'none'); Required = $false; Default = 'claude'; Words = 'the tool of the security reviewer' }
                @{ Name = 'layer2Scan'; Kind = 'enum'; Values = @('claude-security', 'none'); Required = $false; Default = 'claude-security'; Words = 'the tool of the layer-2 scan' }
                @{ Name = 'releaseSecurityScan'; Kind = 'enum'; Values = @('claude-security', 'code-scanning'); Required = $false; Default = 'claude-security'; Words = 'the tool of the release security scan' }
            )
        }
        @{ Name = 'coordinator'; Kind = 'object'; Required = $true; Words = 'the coordinator settings'; Fields = @(
                @{ Name = 'lockIssue'; Kind = 'integer'; Min = 1; Required = $true; Words = 'the lock issue of the coordinator' }
                # Required when the coordinator is the Azure Functions app (a
                # rule in Read-SfTargetSettings); the design names no default.
                @{ Name = 'azureRegion'; Kind = 'string'; Pattern = '^[a-z0-9]+$'; Form = 'eastus2, in lower-case letters and digits only'; Required = $false; Words = 'the Azure region of the Azure Functions app' }
            )
        }
    )
}
