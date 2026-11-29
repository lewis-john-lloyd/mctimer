# PSScriptAnalyzer settings for windows/ and tests/windows/ (CI's windows job).
@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Small internal helpers in a script that runs unattended; there is no one to confirm a -WhatIf.
        'PSUseShouldProcessForStateChangingFunctions',
        # Get-ChildSessionIds returns a list, and its name says so.
        'PSUseSingularNouns'
    )
}
