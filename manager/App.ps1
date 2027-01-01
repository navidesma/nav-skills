param([Parameter(Mandatory)][string]$Directory, [string]$Revision)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
$script:CorePath = Join-Path $Directory 'Core.ps1'
. ([scriptblock]::Create([IO.File]::ReadAllText($script:CorePath)))

$reader = [Xml.XmlReader]::Create((Join-Path $Directory 'Window.xaml'))
try { $script:Window = [Windows.Markup.XamlReader]::Load($reader) }
finally { $reader.Dispose() }
$script:Ui = @{}
foreach ($name in 'AddFolder', 'Refresh', 'Profiles', 'ProfileCount', 'EmptyProfiles', 'Details',
    'EmptyDetails', 'AgentTitle', 'AgentPath', 'Installed', 'Variant', 'Notice', 'NoticeText', 'Files',
    'ShowResults', 'Install', 'Status', 'Revision', 'Overlay', 'OverlayTitle', 'OverlaySummary',
    'OverlayText', 'Approve', 'ApproveText', 'DeleteOld', 'DeleteText', 'Apply', 'CloseOverlay', 'Toolbar', 'Workspace', 'Footer') {
    $script:Ui[$name] = $Window.FindName($name)
}

$script:UserHome = [Environment]::GetFolderPath('UserProfile')
$script:AgentProfiles = @()
$script:SelectedIds = @{}
$script:Variants = @{}
$script:Plans = @{}
$script:Payload = $null
$script:Worker = $null
$script:UpdatingUi = $false
$script:Review = @()
$script:DeletePlan = @()
$script:ReviewedDeletes = @()
$script:ReviewCanWrite = $false
$script:LastResults = @()
$script:SnapshotReady = $false
$script:StateWarning = ''
try { $script:State = Get-NavState }
catch {
    $script:State = @{ Manual = @(); History = @() }
    $script:StateWarning = "Saved profiles could not be read. $($_.Exception.Message)"
}

function Save-ManagerState {
    if ($script:StateWarning) { return }
    try { Save-NavState $script:State }
    catch { $Ui.Revision.Text += "  |  Saved profiles could not be written: $($_.Exception.Message)" }
}

function Get-ProfileLabel ([string]$Id) {
    $pieces = $Id -split '\|', 2
    return "$($pieces[0]): $($pieces[1])"
}

function Get-ManagerVariant ($Profile) {
    if ($script:Variants.ContainsKey($Profile.Id)) { return $script:Variants[$Profile.Id] }
    return $Profile.DefaultVariant
}

function Format-ManagerVariant ([string]$Text) {
    return ($Text -creplace '\bPublic\b', 'Safe' -creplace '\bPersonal\b', 'Controversial version')
}

function Set-ManagerBusy ([bool]$Busy) {
    $Ui.Refresh.IsEnabled = !$Busy
    $Ui.AddFolder.IsEnabled = !$Busy
    $Ui.Profiles.IsEnabled = !$Busy
    $Ui.Variant.IsEnabled = !$Busy -and $script:SnapshotReady
    if ($Busy) { $Ui.Install.IsEnabled = $false }
}

function Update-ManagerDetails {
    $row = $Ui.Profiles.SelectedItem
    $Ui.Details.Visibility = if ($row) { 'Visible' } else { 'Collapsed' }
    $Ui.EmptyDetails.Visibility = if ($row) { 'Collapsed' } else { 'Visible' }
    if (!$row) { return }
    $profile = $row.Profile
    $Ui.AgentTitle.Text = $profile.Agent
    $Ui.AgentPath.Text = "$($profile.Activation)  |  $($profile.Source)`n$($profile.Path)"
    $Ui.Installed.Text = Format-ManagerVariant $profile.Installed
    $variant = Get-ManagerVariant $profile
    $Ui.Variant.SelectedIndex = switch ($variant) { 'Public' { 1 } 'Personal' { 2 } default { 0 } }
    $notices = @()
    if ($variant -eq 'Personal') {
        $notices += 'Instructs agents to track live secrets in Git.'
    }
    if ($profile.Activation -in @('Alternate', 'Manual')) {
        $notices += 'Set the configuration override for this agent to load instructions from this folder.'
    }
    if ($profile.Activation -eq 'Unverified') { $notices += 'This configuration is unverified. Its files are available for inspection.' }
    if (!$script:SnapshotReady) { $notices += 'GitHub is unavailable. Refresh to compare files and synchronize.' }
    if ($profile.Issue) { $notices += $profile.Issue }
    $Ui.Notice.Visibility = if ($notices.Count) { 'Visible' } else { 'Collapsed' }
    $Ui.NoticeText.Text = $notices -join "`n"
    $display = foreach ($item in $script:Plans[$profile.Id]) {
        $needsWrite = $item.Requested -and $item.Status -ne 'Up to date'
        $context = @($item.Note | Where-Object { $_ })
        $others = @($item.Affected | Where-Object { $_ -ne $profile.Id })
        if ($others.Count) {
            $agents = @($others | ForEach-Object { ($_ -split '\|', 2)[0] } | Select-Object -Unique)
            $context += "Shared with $($others.Count) other configuration(s) ($($agents -join ', '))"
        }
        [pscustomobject]@{
            Label = $item.Label
            Path = $item.Path
            StateText = $(if (!$item.Requested) { 'Choose a variant' } elseif (!$needsWrite) { 'Up to date' } elseif ($item.Blocked) { 'Blocked' } else { Format-ManagerVariant $item.Status })
            StateColor = $(if (!$item.Requested) { '#53647C' } elseif (!$needsWrite) { '#20624E' } elseif ($item.Blocked -or $item.Approval) { '#934500' } else { '#2458B1' })
            Context = $context -join "`n"
            ContextVisibility = $(if ($context.Count) { 'Visible' } else { 'Collapsed' })
        }
    }
    $Ui.Files.ItemsSource = @($display | Where-Object { $_ })
}

function Update-ManagerView ([string]$FocusId) {
    $context = $script:UpdatingUi
    $script:UpdatingUi = $true
    try {
        if (!$FocusId -and $Ui.Profiles.SelectedItem) { $FocusId = $Ui.Profiles.SelectedItem.Id }
        $selected = @($script:AgentProfiles | Where-Object { $script:SelectedIds[$_.Id] })
        $rows = foreach ($profile in $script:AgentProfiles) {
            $desired = Get-ManagerVariant $profile
            try {
                $plan = @()
                if ($script:SnapshotReady) {
                    $plan = @(Get-NavPlan $profile $desired $script:Payload $script:State.History $script:SkillIndex $script:AgentProfiles)
                }
            }
            catch { $profile.Issue = $_.Exception.Message; $plan = @() }
            $script:Plans[$profile.Id] = $plan
            $changes = @($plan | Where-Object { $_.Requested -and !$_.Blocked -and $_.Status -ne 'Up to date' }).Count
            $blocks = @($plan | Where-Object { $_.Requested -and $_.Blocked -and $_.Status -ne 'Up to date' }).Count
            $summary = if ($profile.Issue) { 'Needs attention' }
                       elseif (!$script:SnapshotReady) { 'Comparison unavailable' }
                       elseif ($changes -and $blocks) { "$changes pending, $blocks blocked" }
                       elseif ($changes) { "$changes pending" }
                       elseif ($blocks) { "$blocks blocked" }
                       elseif (!$desired) { 'Choose an instructions variant' }
                       else { 'Up to date' }
            if ($script:SnapshotReady -and $desired -and $desired -ne $profile.ManagedVariant) { $summary += '  |  Target: ' + (Format-ManagerVariant $desired) }
            [pscustomobject]@{
                Profile = $profile; Agent = $profile.Agent; Id = $profile.Id; Path = $profile.Path
                Activation = $profile.Activation; AgentsFile = 'AGENTS.md: ' + (Format-ManagerVariant $profile.ManagedVariant); Summary = $summary
                Selected = [bool]$script:SelectedIds[$profile.Id]
                CanSelect = ($script:SnapshotReady -and !$profile.Issue -and $profile.Activation -ne 'Unverified')
                CheckLabel = "Manage $($profile.Agent) at $($profile.Path)"
            }
        }
        $rows = @($rows | Where-Object { $_ })
        $Ui.Profiles.ItemsSource = $rows
        $focused = $rows | Where-Object { $_.Id -eq $FocusId } | Select-Object -First 1
        if ($focused) { $Ui.Profiles.SelectedItem = $focused }
        elseif ($rows.Count) { $Ui.Profiles.SelectedIndex = 0 }
        $Ui.EmptyProfiles.Visibility = if ($rows.Count) { 'Collapsed' } else { 'Visible' }
        $Ui.ProfileCount.Text = "$($rows.Count) found  |  $($selected.Count) selected"
        if ($script:SnapshotReady) {
            $Ui.Status.Text = if ($selected.Count) { "$($selected.Count) configurations selected." } else { 'Select configurations to sync.' }
        }
        Update-ManagerDetails
        $batch = @(Get-ManagerBatch)
        $script:DeletePlan = @()
        if ($script:SnapshotReady -and $selected.Count) {
            $script:DeletePlan = @(Get-NavDeletePlan $script:AgentProfiles $script:Plans $script:SelectedIds $batch)
        }
        $hasChanges = [bool]($batch | Where-Object { $_.Status -ne 'Up to date' } | Select-Object -First 1)
        $hasDuplicates = [bool]$script:DeletePlan.Count
        $Ui.Install.Content = if (!$hasChanges -and $hasDuplicates) { 'Review _duplicates' } else { '_Install / Update' }
        $Ui.Install.IsEnabled = $script:SnapshotReady -and ($hasChanges -or $hasDuplicates)
    }
    finally { $script:UpdatingUi = $context }
}

function Get-ManagerBatch {
    $items = foreach ($profile in $script:AgentProfiles) {
        if ($script:SelectedIds[$profile.Id]) { $script:Plans[$profile.Id] }
    }
    if ($items) { Merge-NavPlan @($items) }
}

function Read-ManagerProfiles ([string]$FocusId) {
    $script:AgentProfiles = @(Find-NavProfile $script:UserHome $script:State.Manual (Get-NavOpenCodeMajor))
    $script:SkillIndex = Get-NavInventory $script:AgentProfiles $script:Payload $script:State.History $script:UserHome
    Update-ManagerView $FocusId
}

function Start-ManagerRefresh ([string]$Pin) {
    if ($script:Worker) { return }
    $script:SnapshotReady = $false
    Set-ManagerBusy $true
    $Ui.Status.Text = 'Checking GitHub and local configurations…'
    $script:Worker = [PowerShell]::Create()
    [void]$script:Worker.AddScript({
        param($CorePath, $Pin)
        $ErrorActionPreference = 'Stop'
        . ([scriptblock]::Create([IO.File]::ReadAllText($CorePath)))
        if (!$Pin) { $Pin = Get-NavRevision }
        Get-NavPayload $Pin
    }).AddArgument($script:CorePath).AddArgument($Pin)
    $script:Operation = $script:Worker.BeginInvoke()
    $script:Timer.Start()
}

function Show-ManagerResults {
    $Ui.OverlayTitle.Text = 'Synchronization results'
    $failed = @($script:LastResults | Where-Object { $_.Result -eq 'Failed' }).Count
    $skipped = @($script:LastResults | Where-Object { $_.Result -eq 'Skipped' }).Count
    $verified = @($script:LastResults | Where-Object { $_.Result -eq 'Verified' }).Count
    $deleted = @($script:LastResults | Where-Object { $_.Result -eq 'Deleted' }).Count
    $Ui.OverlaySummary.Text = "$verified verified  |  $deleted deleted  |  $failed failed  |  $skipped skipped"
    $Ui.OverlayText.Text = ($script:LastResults | ForEach-Object {
        $text = "$($_.Result)  $($_.Path)`n$($_.Message)"
        if ($_.Backup) { $text += "`nBackup: $($_.Backup)" }
        $text
    }) -join "`n`n"
    $Ui.CloseOverlay.Content = '_Close'
    $Ui.Approve.Visibility = 'Collapsed'
    $Ui.DeleteOld.Visibility = 'Collapsed'
    $Ui.Apply.Visibility = 'Collapsed'
    Open-ManagerOverlay
}

function Open-ManagerOverlay {
    foreach ($region in $Ui.Toolbar, $Ui.Workspace, $Ui.Footer) { $region.IsEnabled = $false }
    $Ui.Overlay.Visibility = 'Visible'
    $Ui.CloseOverlay.Focus() | Out-Null
}

function Close-ManagerOverlay {
    $Ui.Overlay.Visibility = 'Collapsed'
    foreach ($region in $Ui.Toolbar, $Ui.Workspace, $Ui.Footer) { $region.IsEnabled = $true }
    $Ui.Install.Focus() | Out-Null
}

$script:Timer = New-Object Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(150)
$script:Timer.Add_Tick({
    if (!$script:Operation.IsCompleted) { return }
    $script:Timer.Stop()
    try {
        $snapshot = $script:Worker.EndInvoke($script:Operation)
        if ($snapshot.Count -ne 1) { throw 'GitHub returned an incomplete snapshot.' }
        $script:Payload = $snapshot[0]
        $script:SnapshotReady = $true
        Read-ManagerProfiles
        $Ui.Revision.Text = 'GitHub main  /  ' + $script:Payload.Revision.Substring(0, 10)
        $knownHashes = @{}
        foreach ($entry in $script:State.History) { $knownHashes[$entry.Source + '|' + $entry.Hash] = $true }
        $newHashes = @(foreach ($path in $script:Payload.Hashes.Keys) {
            $hash = $script:Payload.Hashes[$path]
            if (!$knownHashes.ContainsKey($path + '|' + $hash)) { [pscustomobject]@{ Source = $path; Hash = $hash } }
        })
        if ($newHashes.Count) {
            $script:State.History += $newHashes
            Save-ManagerState
        }
        if ($script:StateWarning) { $Ui.Revision.Text += '  |  ' + $script:StateWarning }
    }
    catch {
        $reason = $_.Exception.GetBaseException().Message
        $script:SnapshotReady = $false
        $script:Payload = $null
        Read-ManagerProfiles
        $Ui.Status.Text = "Could not refresh from GitHub. $reason"
        $Ui.Revision.Text = 'Local profiles are available. Use Refresh to retry synchronization.'
        $Ui.Install.IsEnabled = $false
    }
    finally {
        $script:Worker.Dispose()
        $script:Worker = $null
        Set-ManagerBusy $false
    }
})

function Update-ManagerCheckedRow {
    $restoreFocus = $Ui.Profiles.IsKeyboardFocusWithin
    Update-ManagerView
    if ($restoreFocus -and $Ui.Profiles.SelectedItem) {
        $Ui.Profiles.ScrollIntoView($Ui.Profiles.SelectedItem)
        $Ui.Profiles.UpdateLayout()
        $container = $Ui.Profiles.ItemContainerGenerator.ContainerFromItem($Ui.Profiles.SelectedItem)
        if ($container) { [void]$container.Focus() }
    }
}

$checkChanged = [Windows.RoutedEventHandler]{
    param($sender, $eventArgs)
    if ($script:UpdatingUi -or $script:Worker) { return }
    $box = $eventArgs.OriginalSource
    if ($box -isnot [Windows.Controls.CheckBox] -or !$box.Tag) { return }
    $id = [string]$box.Tag
    if ([bool]$script:SelectedIds[$id] -eq [bool]$box.IsChecked) { return }
    $script:SelectedIds[$id] = [bool]$box.IsChecked
    [void]$Window.Dispatcher.BeginInvoke([Action]{ Update-ManagerCheckedRow })
}
$Ui.Profiles.AddHandler([Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $checkChanged)
$Ui.Profiles.AddHandler([Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $checkChanged)
$Ui.Profiles.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    $container = $eventArgs.OriginalSource
    if ($eventArgs.Key -ne 'Space' -or $container -isnot [Windows.Controls.ListBoxItem] -or !$container.Content.CanSelect) { return }
    $eventArgs.Handled = $true
    if ($eventArgs.IsRepeat) { return }
    $id = $container.Content.Id
    $script:SelectedIds[$id] = ![bool]$script:SelectedIds[$id]
    Update-ManagerCheckedRow
})
$Ui.Profiles.Add_SelectionChanged({
    if ($script:UpdatingUi) { return }
    $script:UpdatingUi = $true
    try { Update-ManagerDetails } finally { $script:UpdatingUi = $false }
})
$Ui.Variant.Add_SelectionChanged({
    if ($script:UpdatingUi -or !$Ui.Profiles.SelectedItem -or !$Ui.Variant.SelectedItem) { return }
    $row = $Ui.Profiles.SelectedItem
    $variant = [string]$Ui.Variant.SelectedItem.Tag
    $script:Variants[$row.Id] = $variant
    if ($row.CanSelect -and $variant -in @('Public', 'Personal')) {
        $script:SelectedIds[$row.Id] = $true
    }
    Update-ManagerView $row.Id
})
$Ui.Refresh.Add_Click({ Start-ManagerRefresh })
$Ui.AddFolder.Add_Click({
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose a user-level agent configuration directory'
    $dialog.ShowNewFolderButton = $false
    try {
        if ($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { return }
        $path = $dialog.SelectedPath
    }
    finally { $dialog.Dispose() }
    $chooser = New-Object Windows.Window
    $chooser.Owner = $Window
    $chooser.Title = 'Add configuration'
    $chooser.WindowStartupLocation = 'CenterOwner'
    $chooser.ResizeMode = 'NoResize'
    $chooser.SizeToContent = 'Height'
    $chooser.Width = 430
    $panel = New-Object Windows.Controls.StackPanel
    $panel.Margin = '18'
    $label = New-Object Windows.Controls.TextBlock
    $label.Text = $path
    $label.TextWrapping = 'Wrap'
    $agents = New-Object Windows.Controls.ComboBox
    $agents.ItemsSource = @($script:AgentNames)
    $agents.Margin = '0,12,0,12'
    $hint = 'Choose the agent that uses this folder.'
    $agents.ToolTip = $hint
    [Windows.Automation.AutomationProperties]::SetName($agents, $hint)
    $candidates = @($script:AgentNames | Where-Object { Test-NavCandidate $_ $path })
    if ($candidates.Count -eq 1) { $agents.SelectedItem = $candidates[0] }
    $button = New-Object Windows.Controls.Button
    $button.Content = '_Add configuration'
    $button.IsDefault = $true
    $button.IsEnabled = $agents.SelectedIndex -ge 0
    $agents.Add_SelectionChanged({ $button.IsEnabled = $agents.SelectedIndex -ge 0 })
    $button.Add_Click({ $chooser.DialogResult = $true })
    foreach ($control in $label, $agents, $button) { [void]$panel.Children.Add($control) }
    $chooser.Content = $panel
    if ($chooser.ShowDialog()) {
        $agent = [string]$agents.SelectedItem
        try {
            $resolved = Resolve-NavPath $path
            $id = "$agent|$resolved"
            if (!($script:AgentProfiles | Where-Object { $_.Id -eq $id -and $_.Activation -ne 'Unverified' })) {
                $script:State.Manual += [pscustomobject]@{ Agent = $agent; Path = $path }
                Save-ManagerState
            }
            Read-ManagerProfiles $id
        }
        catch { $Ui.Status.Text = "Could not add the folder. $($_.Exception.Message)" }
    }
})
$Ui.Install.Add_Click({
    if (!$script:SnapshotReady -or $Ui.Overlay.Visibility -eq 'Visible') { return }
    $script:Review = @(Get-ManagerBatch | Where-Object { $_.Status -ne 'Up to date' })
    $script:ReviewedDeletes = @($script:DeletePlan)
    $writes = @($script:Review | Where-Object { !$_.Blocked })
    if (!$script:Review.Count -and !$script:ReviewedDeletes.Count) { return }
    $deletions = @($script:ReviewedDeletes | Where-Object { !$_.Reason })
    $script:ReviewCanWrite = [bool]$writes.Count
    $skipped = $script:Review.Count - $writes.Count
    $backupApproval = [bool]($writes | Where-Object { $_.Approval } | Select-Object -First 1)
    $personalApproval = [bool]($writes | Where-Object ConfirmPersonal | Select-Object -First 1)
    $approval = $backupApproval -or $personalApproval
    $Ui.OverlayTitle.Text = 'Review changes'
    $Ui.OverlaySummary.Text = "$($writes.Count) writes  |  $skipped blocked  |  GitHub $($script:Payload.Revision.Substring(0, 10))"
    if ($script:ReviewedDeletes.Count) {
        $Ui.OverlaySummary.Text += "`n$($deletions.Count) eligible to delete  |  $($script:ReviewedDeletes.Count - $deletions.Count) kept in place"
    }
    if ($personalApproval) { $Ui.OverlaySummary.Text += "`nThe Controversial version instructs agents to track live secrets in Git." }
    $reviewText = @($script:Review | ForEach-Object {
        $action = if ($_.Blocked) { 'Skip' } elseif ($_.Approval) { 'Back up and replace' } elseif (!$_.Before) { 'Install' } else { 'Update' }
        $affected = ($_.Affected | ForEach-Object { Get-ProfileLabel $_ }) -join ' | '
        $details = "$action  $($_.Label)`n$($_.Path)`nAffected: $affected"
        if ($_.Note) { $details += "`n$($_.Note)" }
        $details
    })
    $reviewText += @(foreach ($duplicate in $script:ReviewedDeletes) {
        $affected = ($duplicate.Affected | ForEach-Object { Get-ProfileLabel $_ }) -join ' | '
        $details = if ($duplicate.Reason) { "Keep $($duplicate.Skill)`n$($duplicate.Path)`n$($duplicate.Reason)" }
                   else { "Delete $($duplicate.Skill) permanently`n$($duplicate.Path)" }
        if ($duplicate.PreferredBy.Count) {
            $preferred = ($duplicate.PreferredBy | ForEach-Object { Get-ProfileLabel $_ }) -join ' | '
            $details += "`nPreferred by $preferred among the detected global paths."
        }
        "$details`nManaged copy: $($duplicate.ManagedEntries -join ' | ')`nAffected: $affected"
    })
    $Ui.OverlayText.Text = $reviewText -join "`n`n"
    $Ui.Approve.IsChecked = $false
    $Ui.DeleteOld.IsChecked = $false
    $Ui.ApproveText.Text = if ($personalApproval -and $backupApproval) { 'I approve applying the Controversial version and replacing the listed files after verified backups.' }
                          elseif ($personalApproval) { 'I approve applying the Controversial version.' }
                          else { 'I approve the listed replacements after backups are verified.' }
    $Ui.Approve.Visibility = if ($approval) { 'Visible' } else { 'Collapsed' }
    $Ui.DeleteText.Text = if ($deletions.Count -eq 1) { 'Permanently delete the listed old copy, including any local edits or extra files.' }
                          else { "Permanently delete the $($deletions.Count) listed old copies, including any local edits or extra files." }
    $Ui.DeleteOld.Visibility = if ($deletions.Count) { 'Visible' } else { 'Collapsed' }
    $Ui.Apply.Visibility = if ($writes.Count -or $deletions.Count) { 'Visible' } else { 'Collapsed' }
    Update-ManagerApply
    $Ui.CloseOverlay.Content = '_Cancel'
    Open-ManagerOverlay
})
function Update-ManagerApply {
    $deleteRequested = $Ui.DeleteOld.Visibility -eq 'Visible' -and $Ui.DeleteOld.IsChecked
    $Ui.Apply.IsEnabled = ($script:ReviewCanWrite -or $deleteRequested) -and
        ($Ui.Approve.Visibility -ne 'Visible' -or $Ui.Approve.IsChecked)
}
$Ui.Approve.Add_Checked({ Update-ManagerApply })
$Ui.Approve.Add_Unchecked({ Update-ManagerApply })
$Ui.DeleteOld.Add_Checked({ Update-ManagerApply })
$Ui.DeleteOld.Add_Unchecked({ Update-ManagerApply })
$Ui.Apply.Add_Click({
    if (!$script:SnapshotReady -or !$Ui.Apply.IsEnabled -or $Ui.Apply.Visibility -ne 'Visible') { return }
    try {
        $script:LastResults = @(Invoke-NavSync $script:Review ([bool]$Ui.Approve.IsChecked))
        if ($Ui.DeleteOld.Visibility -eq 'Visible' -and $Ui.DeleteOld.IsChecked) {
            $script:LastResults += @(Invoke-NavDeletes ($script:ReviewedDeletes | Where-Object { !$_.Reason }) $script:LastResults ([bool]$Ui.DeleteOld.IsChecked))
        }
        Read-ManagerProfiles
        $Ui.ShowResults.Visibility = 'Visible'
        $Ui.Status.Text = 'Synchronization finished. View results for verification and any skipped files.'
        Show-ManagerResults
    }
    catch { $Ui.OverlaySummary.Text = "Synchronization stopped. $($_.Exception.Message)" }
})
$Ui.CloseOverlay.Add_Click({ Close-ManagerOverlay })
$Ui.ShowResults.Add_Click({ Show-ManagerResults })
$Window.Add_PreviewKeyDown({
    param($sender, $eventArgs)
    if ($Ui.Overlay.Visibility -eq 'Visible' -and $eventArgs.Key -eq 'Escape') {
        Close-ManagerOverlay
        $eventArgs.Handled = $true
    }
})
$Window.Add_ContentRendered({
    Read-ManagerProfiles
    Start-ManagerRefresh $Revision
})
$Window.Add_Closed({
    $script:Timer.Stop()
    if ($script:Worker) {
        $script:Worker.Stop()
        $script:Worker.Dispose()
    }
})

[void]$Window.ShowDialog()
