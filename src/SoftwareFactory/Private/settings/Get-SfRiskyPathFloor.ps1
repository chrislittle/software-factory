function Get-SfRiskyPathFloor {
    <#
    .SYNOPSIS
        The floor of risky paths: the built-in paths that always need the
        security pass (design section 5, Merging; SF-RISKY-FLOOR-1 and
        SF-RISKY-FLOOR-2).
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

        .github/copilot-instructions.md and .github/instructions are under
        .github/**. A root name (CLAUDE.md) stands beside its **/ pattern
        (**/CLAUDE.md): a pattern with no * also matches every path under it
        (ConvertFrom-SfPathGlob), and routing counts a pattern with a literal
        head by more rules (Test-SfRouteEntryRisky).

        SF-RISKY-FLOOR-2 added the rule and settings files of other agent
        tools. docs/design.md, section 5, Merging, names the documentation
        page for each one and the date it was read. A file that a rule file
        imports (@path in CLAUDE.md) is not on the floor. That gap is open:
        SF-REVIEWER-RULES-FROM-MAIN-1 will close it, when the reviewers read
        their rules from the default branch.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()
    # A new array on each call: a caller that changes its copy changes
    # nothing here. The order is the order of docs/design.md.
    [string[]]@(
        '.github/**'
        '.factory/**'
        '.claude/**'
        # Review of SF-RISKY-FLOOR-2: Claude Code loads the rules in a
        # subfolder's .claude/rules on demand (Claude Code memory page).
        '**/.claude/**'
        'CLAUDE.md'
        '**/CLAUDE.md'
        'AGENTS.md'
        '**/AGENTS.md'
        'CONTRIBUTING.md'
        # SF-RISKY-FLOOR-2: Claude Code, Gemini CLI, OpenAI Codex, Devin
        # (Windsurf) and Copilot code review instruction files.
        'CLAUDE.local.md'
        '**/CLAUDE.local.md'
        'GEMINI.md'
        '**/GEMINI.md'
        'AGENTS.override.md'
        '**/AGENTS.override.md'
        'AGENTS.local.md'
        '**/AGENTS.local.md'
        'AGENT.md'
        '**/AGENT.md'
        'REVIEW.md'
        '**/REVIEW.md'
        # SF-RISKY-FLOOR-2: MCP server settings, rules, skills and agent
        # settings of Claude Code, Cursor, Copilot CLI, OpenAI Codex and
        # Devin (Windsurf).
        '.mcp.json'
        '.cursor/**'
        '.agents/**'
        '.codex/**'
        '.windsurfrules'
        '.windsurf/**'
        '.devin/**'
    )
}
