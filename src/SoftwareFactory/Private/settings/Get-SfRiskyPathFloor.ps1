function Get-SfRiskyPathFloor {
    <#
    .SYNOPSIS
        The floor of risky paths: the built-in paths that always need the
        security pass (design section 5, Merging; SF-RISKY-FLOOR-1).
    .DESCRIPTION
        Review finding SR-03: a builder's branch can change the files that
        its reviewer obeys (CLAUDE.md, AGENTS.md, CONTRIBUTING.md, the agent
        definitions and skills under .claude), and none of them was risky by
        default. A settings file with both risky lists empty made nothing
        risky at all.

        Test-SfRiskyPath adds these patterns to risk.securityPassPaths. The
        settings file can add paths and never remove one: no field of the
        settings file reaches this list. The floor is for the security pass
        only, never for the layer-2 scan: the layer-2 scan is the owner's own
        scan, and its paths are the owner's choice.

        .github/copilot-instructions.md is under .github/**. CLAUDE.md and
        AGENTS.md stand beside **/CLAUDE.md and **/AGENTS.md: a pattern with
        no * also matches every path under it (ConvertFrom-SfPathGlob).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    # A new array on each call: a caller that changes its copy changes
    # nothing here.
    [string[]]@(
        '.github/**'
        '.factory/**'
        '.claude/**'
        'CLAUDE.md'
        '**/CLAUDE.md'
        'AGENTS.md'
        '**/AGENTS.md'
        'CONTRIBUTING.md'
    )
}
