function Get-SfTargetSettingsField {
    <#
    .SYNOPSIS
        The fields of the target settings file, schema target-settings v10, as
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

    # A path pattern that can match a path GitHub reports. It is a list of
    # folder names with / between them, from the root of the repository. Each
    # name is ** alone, or characters with no /, no backslash and no **, and
    # is not . or .. . No space at either end. So ./infra/**, /infra/**,
    # infra/, infra//x, a**/b and src\x are refused: each one was read before
    # and matched nothing (SF-SETTINGS-1 review). Test-SfRiskyPath is the one
    # classifier of risky paths for the factory, so a pattern it cannot match
    # must not get in.
    # A control character (a tab, a line break) is refused inside a name too.
    # !, {, } and a comma are refused since version 10 (SF-RISKY-GLOB-1;
    # design section 7, When a Paths entry is risky): ConvertFrom-SfPathGlob
    # reads each one as plain text, so !infra/** and src/{a,b}/k.ps1 matched
    # no path that the owner meant. The rule is built from this one list, and the reader names the
    # same characters in its refusal (RefusedCharacters).
    $globRefused = '!{},'
    $globSegment = '(?:\*\*|(?!\.{1,2}(?:/|$))(?:[^/\\*' + $globRefused + '\x00-\x1F\x7F]|\*(?!\*))+)'
    $globPattern = '^(?!\s)(?!.*\s$)' + $globSegment + '(?:/' + $globSegment + ')*$'

    # The places where a builder runs, in the words of the registry's runsOn
    # (schemas/work-types.schema.json): only the places of a builder.
    $placePattern = '^(pc|github-hosted-runner|anthropic-cloud)$'
    $placeForm = 'pc, github-hosted-runner or anthropic-cloud'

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
                @{ Name = 'securityPassPaths'; Kind = 'globs'; Pattern = $globPattern; RefusedCharacters = $globRefused; Required = $true; Words = 'the paths that need the security pass' }
                @{ Name = 'layer2ScanPaths'; Kind = 'globs'; Pattern = $globPattern; RefusedCharacters = $globRefused; Required = $true; Words = 'the paths that need the layer-2 scan' }
            )
        }
        # SF-FAIL-BEFORE-PASS-AFTER-1 (design section 5, The test record):
        # the section switches the test record check on (Test-SfTestRecordOn;
        # the reader gives no testRecord field for a file with no section).
        # A job needs no test record when every path it changes is on this
        # list. With the section and no list, every job needs one.
        # Test-SfTestRecordNeeded is the one reader of the list.
        @{ Name = 'testRecord'; Kind = 'object'; Required = $false; Words = 'the test record rule'; Fields = @(
                @{ Name = 'notNeededPaths'; Kind = 'globs'; Pattern = $globPattern; RefusedCharacters = $globRefused; Required = $false; Words = 'the paths that need no test record' }
                # SF-TEST-RECORD-WRITER-1 (design section 5, The test record,
                # What writes it; version 6): the test command and the test
                # files, which the test record workflow reads from main only
                # (Get-SfTestRunPlan). The reader holds testCommand to one
                # {testFile} item that is not the first.
                @{ Name = 'testCommand'; Kind = 'strings'; MinItems = 2; Pattern = '^[^\u0000-\u001f\u007f]+$'; Form = 'a text with no control character'; Required = $false; Words = 'the test command' }
                @{ Name = 'testPaths'; Kind = 'globs'; Pattern = $globPattern; RefusedCharacters = $globRefused; Required = $false; Words = 'the patterns of the test files' }
            )
        }
        # SF-GAMING-REVIEW-1 (design section 5, The gaming answer, The
        # switch): true turns the gaming check on. Test-SfGamingCheckOn is the
        # one reader. Off by default, so a target opts in.
        @{ Name = 'gamingCheck'; Kind = 'boolean'; Required = $false; Default = $false; Words = 'the switch of the gaming check' }
        # SF-JOB-FACTS-1 (design section 4, The job facts; section 7, How the
        # coordinator routes a job): the definition of each complexity, which
        # the decider reads, and the places where a builder of each
        # complexity may run, in the words of the registry's runsOn. Each
        # value has the default that design section 9 names.
        # Get-SfComplexityPlace is the one reader of the places.
        # SF-ROUTE-BUILDER-HOST-1: the default of the complex places is the
        # default of version 8. A file of version 2 to 7 keeps its old
        # default: Read-SfTargetSettings puts it back from
        # Get-SfComplexPlaceDefault.
        @{ Name = 'complexity'; Kind = 'object'; Required = $false; Words = 'the complexity rules'; Fields = @(
                @{ Name = 'simple'; Kind = 'object'; Required = $false; Words = 'the rule of a simple job'; Fields = @(
                        @{ Name = 'definition'; Kind = 'string'; Required = $false; Default = 'The item says exactly what to change. The change follows a pattern that the repository already has. One builder can finish it in one round.'; Words = 'the definition of a simple job' }
                        @{ Name = 'runsOn'; Kind = 'strings'; MinItems = 1; Pattern = $placePattern; Form = $placeForm; Required = $false; Default = @('pc', 'github-hosted-runner', 'anthropic-cloud'); Words = 'the places of a simple job' }
                    )
                }
                @{ Name = 'complex'; Kind = 'object'; Required = $false; Words = 'the rule of a complex job'; Fields = @(
                        @{ Name = 'definition'; Kind = 'string'; Required = $false; Default = 'The change needs a design choice that the item does not make, changes many parts, or has a rule that is hard to test.'; Words = 'the definition of a complex job' }
                        @{ Name = 'runsOn'; Kind = 'strings'; MinItems = 1; Pattern = $placePattern; Form = $placeForm; Required = $false; Default = @('pc', 'anthropic-cloud'); Words = 'the places of a complex job' }
                    )
                }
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
        # Which tool fills each role is in the work-type registry (design
        # section 7), not here. Who makes the merge call is a decision the owner
        # makes for each target (design section 5); until then it is not
        # decided. Version 9 added merge-workflow (SF-MERGE-WORKFLOW-1): the
        # merge workflow, with the merge GitHub App, makes the call.
        @{ Name = 'mergeCall'; Kind = 'enum'; Values = @('not-decided', 'coordinator-routine', 'azure-functions', 'owner-command', 'merge-workflow');Required = $false; Default = 'not-decided'; Words = 'who makes the merge call' }
        # The accounts whose comments count as the factory's own (design
        # section 5: the lock counts only the coordinator's comments; on a
        # public repository anybody can comment). Measured: a routine's comment
        # carries the owner's GitHub user with performed_via_github_app
        # "claude". No default: the accounts are the target's own.
        @{ Name = 'trustedSources'; Kind = 'objects'; Required = $true; Words = 'the trusted sources'; Fields = @(
                @{ Name = 'kind'; Kind = 'enum'; Values = @('coordinator', 'reviewer', 'securityReviewer', 'layer2ScanRecord', 'testRecord', 'decider'); Required = $true; Words = 'the kind of a trusted source' }
                @{ Name = 'login'; Kind = 'string'; Pattern = '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\[bot\])?$'; Form = '<login>, or <app>[bot] for a GitHub App'; Required = $true; Words = 'the login of a trusted source' }
                @{ Name = 'performedViaGitHubApp'; Kind = 'string'; Pattern = '^[a-z0-9-]+$'; Form = 'the GitHub App name in lower-case letters, digits and dashes, such as claude'; Nullable = $true; Required = $true; Words = 'the GitHub App of a trusted source' }
            )
        }
        # SF-MERGE-PROOF-2 (design section 4, The control issue): a pause or
        # a release stop label counts only when one of these accounts set it.
        # A person's login only: a GitHub App ([bot]) is not an owner. No
        # default: the accounts are the target's own.
        @{ Name = 'owners'; Kind = 'strings'; MinItems = 1; Pattern = '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$'; Form = '<login>, a GitHub account with no [bot]'; Required = $true; Words = 'the owners' }
        # The issue whose labels pause the factory and stop merging for a
        # release. null until the owner names one: the pause and the release
        # stop are then Not known, and the guard refuses every merge.
        @{ Name = 'controlIssue'; Kind = 'integer'; Min = 1; Nullable = $true; Required = $true; Words = 'the control issue' }
        # Design section 8: the version being worked on, or null when no
        # version is in work (then only items with no version may merge).
        @{ Name = 'versionInWork'; Kind = 'string'; Pattern = '^[0-9]+[.][0-9]+[.][0-9]+$'; Form = 'x.y.z in digits, such as 1.2.0'; Nullable = $true; Required = $true; Words = 'the version in work' }
        # The coordinator role is chosen in the registry, so the reader cannot
        # tell which of these two the target needs. Get-SfCoordinatorSettingsProblem
        # checks them against the registry's choice. The design names no default.
        @{ Name = 'coordinator'; Kind = 'object'; Required = $false; Words = 'the coordinator settings'; Fields = @(
                @{ Name = 'lockIssue'; Kind = 'integer'; Min = 1; Required = $false; Words = 'the lock issue of the coordinator' }
                @{ Name = 'azureRegion'; Kind = 'string'; Pattern = '^[a-z0-9]+$'; Form = 'eastus2, in lower-case letters and digits only'; Required = $false; Words = 'the Azure region of the Azure Functions app' }
            )
        }
    )
}
