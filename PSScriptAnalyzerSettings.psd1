@{
    # ParseError: a syntax error, and a file that the analyzer could not read.
    # Without it, both pass with no finding (SF-RUNNER-STOP-1).
    Severity     = @('Error', 'Warning', 'ParseError')
    ExcludeRules = @(
        # The tools write progress for the person who runs them.
        'PSAvoidUsingWriteHost',
        # No step asks for confirmation (CLAUDE.md hard rule 6), so a
        # ShouldProcess prompt in the execution path is wrong.
        'PSUseShouldProcessForStateChangingFunctions'
    )
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('7.2')
        }
    }
}
