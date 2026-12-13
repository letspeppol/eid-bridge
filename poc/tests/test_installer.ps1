# SPDX-FileCopyrightText: Let's Peppol contributors
# SPDX-License-Identifier: MIT
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Msi, [switch]$PerUser)
$ErrorActionPreference = 'Stop'
$installer = New-Object -ComObject WindowsInstaller.Installer
$path = (Resolve-Path -LiteralPath $Msi).Path
$database = $installer.OpenDatabase($path, 0)
function Rows([string]$sql, [int]$columns) {
    $view = $database.OpenView($sql)
    try {
        $null = $view.Execute()
        while ($record = $view.Fetch()) {
            $row = @(for ($index = 1; $index -le $columns; $index++) { $record.StringData($index) })
            ,$row
        }
    } finally { $null = $view.Close() }
}
function Assert([bool]$condition, [string]$message) {
    if (-not $condition) { throw $message }
}
$properties = @{}
foreach ($row in Rows 'SELECT `Property`, `Value` FROM `Property`' 2) { $properties[$row[0]] = $row[1] }
$summary = $database.SummaryInformation(0)
$limitedPrivileges = ([int]$summary.Property(15) -band 8) -ne 0
if ($PerUser) {
    Assert ($properties.ProductName -eq "Let's Peppol eID Bridge (Per User)") 'Wrong per-user branding.'
    Assert ($properties.UpgradeCode -eq '{2DEA5993-032F-44A7-A28B-11935796425D}') 'Wrong per-user upgrade identity.'
    Assert (-not $properties.ALLUSERS -and $limitedPrivileges) 'Installer must declare limited, per-user installation.'
} else {
    Assert ($properties.ProductName -eq "Let's Peppol eID Bridge") 'Wrong product branding.'
    Assert ($properties.UpgradeCode -eq '{B78C4195-034D-40D0-B28C-B0BC36B2D437}') 'Wrong upgrade identity.'
    Assert ($properties.ALLUSERS -eq '1' -and -not $limitedPrivileges) 'Installer must use protected machine installation.'
}
Assert ($properties.ARPHELPLINK -eq 'https://be.letspeppol.org/onboarding' -and
    $properties.ARPURLINFOABOUT -eq 'https://be.letspeppol.org/onboarding') 'Wrong support link.'
$requiredProperties = @('OWNINSTALLDIR','EXISTING_INSTALL_DIR','EXPECTEDHOST','EXPECTEDFIREFOXHOST','OSARCH','OSBUILD')
if ($PerUser) { $requiredProperties += 'MACHINEINSTALLDIR' } else {
    $requiredProperties += 'EDGE_EXTENSION_UPDATE','CHROME_EXTENSION_UPDATE','OWN_EDGE_EXTENSION_REQUEST','OWN_CHROME_EXTENSION_REQUEST'
}
foreach ($property in $requiredProperties) {
    Assert ($property -in ($properties.SecureCustomProperties -split ';')) "Property $property must reach the execute sequence."
}
$logShortcut = @(Rows 'SELECT `Shortcut`, `Target`, `Arguments` FROM `Shortcut`' 3 | Where-Object { $_[0] -eq 'LogFolder' })
Assert ($logShortcut.Count -eq 1 -and $logShortcut[0][1] -eq '[WindowsFolder]explorer.exe' -and
    $logShortcut[0][2] -eq 'shell:Personal') 'Log shortcut must resolve the launching user, not the installer administrator.'
$registry = @(Rows 'SELECT `Registry`, `Root`, `Key`, `Name`, `Value`, `Component_` FROM `Registry`' 6)
$hosts = @($registry | Where-Object { $_[2] -like '*NativeMessagingHosts\eu.webeid' })
$expectedHostCount = if ($PerUser) { 3 } else { 6 }
$expectedHostRoot = if ($PerUser) { '1' } else { '2' }
Assert ($hosts.Count -eq $expectedHostCount) 'Wrong number of native host registrations.'
foreach ($hostRow in $hosts) {
    Assert ($hostRow[1] -eq $expectedHostRoot) 'Wrong root for native host registration.'
    $manifest = if ($hostRow[2] -like '*\Mozilla\*') { 'eu.webeid.firefox.json' } else { 'eu.webeid.json' }
    Assert ($hostRow[4] -eq "[INSTALLFOLDER]$manifest") 'Wrong manifest registration value.'
}
$requests = @($registry | Where-Object { $_[2] -match '^SOFTWARE\\(Microsoft\\Edge|Google\\Chrome)\\Extensions\\' })
$expectedRequestCount = if ($PerUser) { 0 } else { 2 }
Assert ($requests.Count -eq $expectedRequestCount) 'Wrong number of browser extension requests.'
foreach ($request in $requests) {
    Assert ($request[1] -eq '2' -and $request[3] -eq 'update_url') 'Wrong external extension registration.'
    $expectedUrl = if ($request[2] -like '*Microsoft\Edge*') { 'https://edge.microsoft.com/extensionwebstorebase/v1/crx' } else { 'https://clients2.google.com/service/update2/crx' }
    Assert ($request[4] -eq $expectedUrl) 'Extension must come from the official browser store.'
}
Assert (@($registry | Where-Object { $_[2] -like 'SOFTWARE\Policies\*' }).Count -eq 0) 'Installer must not force-install extensions or introduce browser policies.'
$extensionComponents = @(Rows 'SELECT `Component`, `Attributes`, `Condition` FROM `Component`' 3 |
    Where-Object { $_[0] -in 'EdgeExtensionRequest','ChromeExtensionRequest' })
Assert ($extensionComponents.Count -eq $expectedRequestCount) 'Wrong number of extension components.'
foreach ($component in $extensionComponents) {
    Assert (([int]$component[1] -band 256) -eq 0 -and ([int]$component[1] -band 64) -eq 0) 'Store requests must use the 32-bit registry view and preserve their initial ownership.'
}
$searches = @(Rows 'SELECT `Signature_`, `Root`, `Key`, `Name`, `Type` FROM `RegLocator`' 5)
$hostSearches = @($searches | Where-Object { $_[2] -like '*NativeMessagingHosts\eu.webeid' })
$expectedSearchCount = if ($PerUser) { 9 } else { 12 }
Assert ($hostSearches.Count -eq $expectedSearchCount) 'Wrong number of conflict lookups.'
if ($PerUser) {
    Assert (@($registry | Where-Object { $_[1] -ne '1' }).Count -eq 0) 'Per-user package writes outside HKCU.'
    Assert (@(Rows "SELECT `Name` FROM `_Tables` WHERE `Name` = 'MsiLockPermissionsEx'" 1).Count -eq 0) 'Per-user package must inherit profile ACLs.'
    $directories = @{}
    foreach ($row in Rows 'SELECT `Directory`, `Directory_Parent`, `DefaultDir` FROM `Directory`' 3) { $directories[$row[0]] = $row }
    Assert ($directories.INSTALLFOLDER[1] -eq 'UserPrograms' -and $directories.UserPrograms[1] -eq 'LocalAppDataFolder' -and
        $directories.UserPrograms[2] -eq 'Programs') 'Payload must be under LocalAppData\\Programs.'
    $removalFolders = @(Rows 'SELECT `FileName`, `DirProperty`, `InstallMode` FROM `RemoveFile`' 3 |
        Where-Object { -not $_[0] -and $_[2] -eq '2' } | ForEach-Object { $_[1] })
    foreach ($directory in $directories.Keys | Where-Object { $_ -like 'D_*' -or $_ -in 'INSTALLFOLDER','BridgeMenu' }) {
        Assert ($directory -in $removalFolders) "Missing folder cleanup for $directory."
    }
    $registryIds = @($registry | ForEach-Object { $_[0] })
    foreach ($row in Rows 'SELECT `Component`, `Attributes`, `KeyPath` FROM `Component`' 3) {
        Assert (([int]$row[1] -band 4) -and $row[2] -in $registryIds) "Component $($row[0]) needs a per-user registry key path."
    }
} else {
    $lock = @(Rows 'SELECT `LockObject`, `Table`, `SDDLText` FROM `MsiLockPermissionsEx`' 3)
    Assert ($lock.Count -eq 1 -and $lock[0][0] -eq 'INSTALLFOLDER' -and $lock[0][1] -eq 'CreateFolder' -and
        $lock[0][2] -eq 'O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)') 'Missing protected directory ACL.'
}
Assert (@(Rows 'SELECT `File` FROM `File`' 1).Count -gt 10) 'Runtime payload is incomplete.'

# Opening a package/evaluating conditions does not install it or change registry values.
$session = $installer.OpenPackage($path, 1)
function SetProperty([string]$name, [string]$value) {
    $null = $session.GetType().InvokeMember('Property', 'SetProperty', $null, $session, @($name,$value))
}
# Read-only UI checks: no custom action is run and no browser is opened.
Assert ($properties.WixShellExecTarget -eq 'https://be.letspeppol.org/onboarding' -and
    $properties.WIXUI_EXITDIALOGOPTIONALCHECKBOXTEXT -eq "Open Let's Peppol onboarding") 'Finish must lead to onboarding.'
$actions = @{}
foreach ($row in Rows 'SELECT `Action`, `Type`, `Source`, `Target` FROM `CustomAction`' 4) { $actions[$row[0]] = $row }
$executeActions = @(Rows 'SELECT `Action` FROM `InstallExecuteSequence`' 1 | ForEach-Object { $_[0] })
Assert ('OpenBrowserSetup' -notin $executeActions) 'Silent install must never launch onboarding.'
Assert (@($searches | Where-Object { $_[2] -like '*UrlAssociations*' }).Count -eq 0) 'Installer must leave browser selection to the website.'
$launch = $actions.OpenBrowserSetup
Assert ($launch[2] -eq 'Wix4UtilCA_X64' -and $launch[3] -eq 'WixShellExec' -and
    ([int]$launch[1] -band (1024 + 2048)) -eq 0 -and ([int]$launch[1] -band 63) -eq 1) 'Browser launch must be immediate and impersonate the installing user.'
$finishEvents = @(Rows 'SELECT `Event`, `Argument`, `Condition`, `Ordering` FROM `ControlEvent` WHERE `Dialog_` = ''ExitDialog'' AND `Control_` = ''Finish''' 4)
$openEvent = @($finishEvents | Where-Object { $_[0] -eq 'DoAction' -and $_[1] -eq 'OpenBrowserSetup' })
$closeEvent = @($finishEvents | Where-Object { $_[0] -eq 'EndDialog' })
Assert ($openEvent.Count -eq 1 -and $closeEvent.Count -eq 1 -and [int]$openEvent[0][3] -lt [int]$closeEvent[0][3]) 'Onboarding must launch before Finish dismisses the dialog.'
foreach ($case in @(@('','', '1',1), @('','', '',0), @('1','', '1',0), @('','ALL', '1',0))) {
    SetProperty 'Installed' $case[0]
    SetProperty 'REMOVE' $case[1]
    SetProperty 'WIXUI_EXITDIALOGOPTIONALCHECKBOX' $case[2]
    Assert ($session.EvaluateCondition($openEvent[0][2]) -eq $case[3]) 'Setup launch must respect the checkbox and skip maintenance/removal.'
}
SetProperty 'Installed' ''
SetProperty 'REMOVE' ''
$hostConditions = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 |
    Where-Object { $_[1] -like 'A different Web eID*' } | ForEach-Object { $_[0] })
if ($PerUser) {
    Assert ($hostConditions.Count -eq 3 -and @($hostConditions | Where-Object Length -gt 255).Count -eq 0) 'Per-user host conditions exceed the MSI column limit or are missing.'
} else {
    Assert ($hostConditions.Count -eq 1) 'Machine-wide host condition is missing.'
}
function EvaluateHostConditions {
    foreach ($condition in $hostConditions) {
        if ($session.EvaluateCondition($condition) -ne 1) { return 0 }
    }
    return 1
}
$directoryCondition = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 | Where-Object { $_[1] -like 'The installation folder*' })[0][0]
$osCondition = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 | Where-Object { $_[1] -like "Let's Peppol eID Bridge requires*" })[0][0]
foreach ($extensionComponent in $extensionComponents) {
    $browser = $extensionComponent[0].Replace('ExtensionRequest','').ToUpperInvariant()
    $condition = $extensionComponent[2]
    # A fresh request is owned; pre-existing requests are retained without ownership.
    SetProperty 'OWNINSTALLDIR' ''
    SetProperty "${browser}_EXTENSION_UPDATE" ''
    SetProperty "OWN_${browser}_EXTENSION_REQUEST" ''
    Assert ($session.EvaluateCondition($condition) -eq 1) 'Fresh extension request rejected.'
    $storeUrl = if ($browser -eq 'EDGE') { 'https://edge.microsoft.com/extensionwebstorebase/v1/crx' } else { 'https://clients2.google.com/service/update2/crx' }
    SetProperty "${browser}_EXTENSION_UPDATE" $storeUrl
    Assert ($session.EvaluateCondition($condition) -eq 0) 'Pre-existing request would be claimed.'
    SetProperty 'OWNINSTALLDIR' 'C:\Program Files\LetsPeppol eID Bridge\'
    Assert ($session.EvaluateCondition($condition) -eq 0) 'Upgrade would claim a previously unowned request.'
    SetProperty "OWN_${browser}_EXTENSION_REQUEST" '1'
    Assert ($session.EvaluateCondition($condition) -eq 1) 'Upgrade lost its owned request.'
    $sourceCondition = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 | Where-Object { $_[1] -like "The Web eID $browser extension*" })[0][0]
    Assert ($session.EvaluateCondition($sourceCondition) -eq 1) 'Official extension store rejected.'
    SetProperty "${browser}_EXTENSION_UPDATE" 'https://other.example/update'
    Assert ($session.EvaluateCondition($sourceCondition) -eq 0) 'Unrelated extension source would be overwritten.'
    SetProperty "${browser}_EXTENSION_UPDATE" ''
    Assert ($session.EvaluateCondition($sourceCondition) -eq 1) 'Empty extension source rejected.'
}
foreach ($browser in 'EDGE','CHROME','FIREFOX') {
    foreach ($view in '32','64') {
        foreach ($hive in 'HKCU','HKLM') { SetProperty "HOST_${browser}_${view}_${hive}" '' }
    }
}
SetProperty 'OWNINSTALLDIR' ''
SetProperty 'EXISTING_INSTALL_DIR' ''
Assert ((EvaluateHostConditions) -eq 1) 'Clean registration state rejected.'
Assert ($session.EvaluateCondition($directoryCondition) -eq 1) 'Clean install directory rejected.'
if ($PerUser) {
    $scopeCondition = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 | Where-Object { $_[1] -like 'This installer is for the current Windows user*' })[0][0]
    $migrationCondition = @(Rows 'SELECT `Condition`, `Description` FROM `LaunchCondition`' 2 | Where-Object { $_[1] -like "The machine-wide Let's Peppol eID Bridge is installed*" })[0][0]
    Assert ($session.EvaluateCondition($scopeCondition) -eq 1) 'Per-user scope rejected.'
    SetProperty 'ALLUSERS' '1'
    Assert ($session.EvaluateCondition($scopeCondition) -eq 0) 'Machine-scope override accepted.'
    SetProperty 'ALLUSERS' ''
    SetProperty 'MACHINEINSTALLDIR' 'C:\Program Files\LetsPeppol eID Bridge\'
    SetProperty 'HOST_EDGE_64_HKLM' 'C:\Program Files\LetsPeppol eID Bridge\eu.webeid.json'
    Assert ($session.EvaluateCondition($migrationCondition) -eq 0 -and (EvaluateHostConditions) -eq 1) 'An installed machine-wide Bridge must get a specific migration error.'
    SetProperty 'Installed' '1'
    Assert ($session.EvaluateCondition($migrationCondition) -eq 1 -and (EvaluateHostConditions) -eq 1) 'Per-user maintenance must leave machine registrations alone.'
    SetProperty 'Installed' ''
    SetProperty 'MACHINEINSTALLDIR' ''
    SetProperty 'HOST_EDGE_64_HKLM' ''
    Assert ($session.EvaluateCondition($migrationCondition) -eq 1) 'Clean migration state rejected.'
}
SetProperty 'HOST_EDGE_64_HKCU' 'C:\LetsPeppolPoC\eu.webeid.json'
Assert ((EvaluateHostConditions) -eq 0) 'PoC registration would shadow installer.'
SetProperty 'HOST_EDGE_64_HKCU' ''
SetProperty 'HOST_CHROME_32_HKLM' 'C:\OtherApp\eu.webeid.json'
Assert ((EvaluateHostConditions) -eq 0) 'Other native host would be overwritten.'
SetProperty 'HOST_CHROME_32_HKLM' ''
$expectedPath = if ($PerUser) { 'C:\Users\BridgeUser\AppData\Local\Programs\LetsPeppol eID Bridge\' } else { 'C:\Program Files\LetsPeppol eID Bridge\' }
$ownedHostProperty = if ($PerUser) { 'HOST_EDGE_64_HKCU' } else { 'HOST_EDGE_64_HKLM' }
SetProperty 'EXISTING_INSTALL_DIR' $expectedPath
Assert ($session.EvaluateCondition($directoryCondition) -eq 0) 'Unknown existing directory accepted.'
SetProperty 'OWNINSTALLDIR' $expectedPath
SetProperty 'EXPECTEDHOST' "${expectedPath}eu.webeid.json"
SetProperty 'EXPECTEDFIREFOXHOST' "${expectedPath}eu.webeid.firefox.json"
SetProperty $ownedHostProperty "${expectedPath}eu.webeid.json"
Assert ((EvaluateHostConditions) -eq 1) 'Own upgrade registration rejected.'
Assert ($session.EvaluateCondition($directoryCondition) -eq 1) 'Own upgrade directory rejected.'
SetProperty 'Installed' '1'
SetProperty $ownedHostProperty 'C:\OtherApp\eu.webeid.json'
Assert ((EvaluateHostConditions) -eq 0) 'Removal/maintenance could delete another host.'
SetProperty 'Installed' ''
SetProperty 'VersionNT64' '603'
SetProperty 'OSBUILD' '22000'
SetProperty 'OSARCH' 'AMD64'
Assert ($session.EvaluateCondition($osCondition) -eq 1) 'Supported Windows 11 x64 rejected.'
SetProperty 'OSBUILD' '17763'
Assert ($session.EvaluateCondition($osCondition) -eq 1) 'Windows 10 version 1809 x64 rejected.'
SetProperty 'OSBUILD' '17762'
Assert ($session.EvaluateCondition($osCondition) -eq 0) 'A Windows build older than 1809 was accepted.'
SetProperty 'OSBUILD' '22000'
SetProperty 'OSARCH' 'ARM64'
Assert ($session.EvaluateCondition($osCondition) -eq 0) 'Untested ARM64 accepted.'
Write-Output 'MSI metadata, install scope, onboarding launch, registration ownership, and conflict/upgrade/OS conditions passed. No installation was performed.'
