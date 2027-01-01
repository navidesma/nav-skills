Set-StrictMode -Version 2

$script:Repository = 'navidesma/nav-skills'
$script:StateRoot = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'nav-skills'
$script:AgentNames = @('Codex', 'Claude Code', 'OpenCode')

function Get-NavRevision {
    $commit = Invoke-RestMethod "https://api.github.com/repos/$script:Repository/commits/main" -TimeoutSec 25 -ErrorAction Stop
    if ($commit.sha -notmatch '^[a-f0-9]{40}$') { throw 'GitHub returned an invalid revision for main.' }
    return $commit.sha
}

function Get-NavHash ([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '') }
    finally { $sha.Dispose() }
}

function Get-NavFileHash ([string]$Path) {
    if ([IO.File]::Exists($Path)) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash }
    return ''
}

function Get-NavTextHash ([byte[]]$Bytes) {
    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    try { return Get-NavHash ($utf8.GetBytes($utf8.GetString($Bytes).Replace("`r`n", "`n"))) }
    catch [Text.DecoderFallbackException] { return '' }
}

function Get-NavDuplicateFingerprint ($Files) {
    $names = [string[]]@($Files.Keys)
    [Array]::Sort($names, [StringComparer]::Ordinal)
    $lines = foreach ($name in $names) { "$($Files[$name])  $name" }
    return Get-NavHash ([Text.Encoding]::UTF8.GetBytes(($lines -join "`n")))
}

function New-NavPayload ([string]$Revision, [hashtable]$Files) {
    foreach ($required in 'public/AGENTS.md', 'personal/AGENTS.md') {
        if (!$Files.ContainsKey($required)) { throw "Snapshot is missing $required." }
    }
    $skills = @($Files.Keys | Where-Object { $_ -cmatch '^[a-z][a-z0-9-]*/SKILL\.md$' } |
        ForEach-Object { ($_ -split '/')[0] } | Sort-Object)
    if (!$skills.Count) { throw 'Snapshot contains no nav-skills.' }
    $hashes = @{}
    foreach ($path in $Files.Keys) { $hashes[$path] = Get-NavHash $Files[$path] }
    $variantAliases = @{}
    foreach ($variant in 'Public', 'Personal') {
        $path = $variant.ToLowerInvariant() + '/AGENTS.md'
        $textHash = Get-NavTextHash $Files[$path]
        if ($textHash) { $variantAliases[$textHash] = $variant }
    }
    [pscustomobject]@{ Revision = $Revision; Files = $Files; Hashes = $hashes; Skills = $skills; VariantAliases = $variantAliases }
}

function Get-NavPayload ([string]$Revision) {
    if ($Revision -notmatch '^[a-f0-9]{40}$') { throw 'Invalid snapshot revision.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('nav-skills-' + [guid]::NewGuid() + '.zip')
    try {
        Invoke-WebRequest "https://codeload.github.com/$script:Repository/zip/$Revision" -UseBasicParsing -TimeoutSec 40 -OutFile $temp -ErrorAction Stop
        $archive = [IO.Compression.ZipFile]::OpenRead($temp)
        try {
            $entries = [Collections.Generic.Dictionary[string, IO.Compression.ZipArchiveEntry]]::new([StringComparer]::Ordinal)
            foreach ($entry in $archive.Entries) {
                $parts = $entry.FullName -split '/', 2
                if ($parts.Count -eq 2 -and $entry.Name) { $entries.Add($parts[1], $entry) }
            }
            $roots = @($entries.Keys | Where-Object { $_ -cmatch '^[a-z][a-z0-9-]*/SKILL\.md$' } |
                ForEach-Object { ($_ -split '/')[0] })
            $files = @{}
            foreach ($path in $entries.Keys) {
                if ($path -notin @('public/AGENTS.md', 'personal/AGENTS.md') -and ($path -split '/')[0] -notin $roots) { continue }
                if ($files.ContainsKey($path)) { throw "Snapshot has multiple Windows entries for $path." }
                foreach ($part in ($path -split '/')) {
                    if ($part -notmatch '^[a-z0-9_.-]+$' -or $part.EndsWith('.') -or $part -eq '.git' -or
                        $part -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
                        throw "Snapshot contains an unsupported Windows path: $path"
                    }
                }
                $entry = $entries[$path]
                $stream = $entry.Open()
                $buffer = New-Object IO.MemoryStream
                try { $stream.CopyTo($buffer); $files[$path] = $buffer.ToArray() }
                finally { $buffer.Dispose(); $stream.Dispose() }
            }
            return New-NavPayload $Revision $files
        }
        finally { $archive.Dispose() }
    }
    finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

function Resolve-NavPath ([string]$Path, [int]$Depth = 0) {
    if ($Depth -gt 32) { throw "Too many filesystem links at $Path." }
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -eq [IO.Path]::GetPathRoot($full)) { return $full }
    $full = $full.TrimEnd('\', '/')
    $parent = Resolve-NavPath ([IO.Path]::GetDirectoryName($full)) $Depth
    $resolved = Join-Path $parent ([IO.Path]::GetFileName($full))
    $item = Get-Item -LiteralPath $resolved -Force -ErrorAction SilentlyContinue
    if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        if ($item.LinkType -notin @('Junction', 'SymbolicLink') -or !$item.Target) {
            throw "Cannot resolve the filesystem link at $resolved."
        }
        $target = [string]@($item.Target)[0]
        if (![IO.Path]::IsPathRooted($target)) { $target = Join-Path $parent $target }
        return Resolve-NavPath $target ($Depth + 1)
    }
    return $resolved
}

function Get-NavState {
    $path = Join-Path $script:StateRoot 'state.json'
    if ([IO.File]::Exists($path)) {
        $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        return @{ Manual = @($saved.Manual | Where-Object { $_ }); History = @($saved.History | Where-Object { $_ }) }
    }
    return @{ Manual = @(); History = @() }
}

function Save-NavState ($State) {
    [void][IO.Directory]::CreateDirectory($script:StateRoot)
    $path = Join-Path $script:StateRoot 'state.json'
    $temp = Join-Path $script:StateRoot ([guid]::NewGuid().ToString() + '.tmp')
    try {
        [IO.File]::WriteAllText($temp, ($State | ConvertTo-Json -Depth 6))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp, $path, [NullString]::Value) }
        else { [IO.File]::Move($temp, $path) }
    }
    finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

function Get-NavOpenCodeMajor {
    $commands = @(Get-Command opencode, opencode2 -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandType -in @('Application', 'ExternalScript') })
    foreach ($command in $commands) {
        $directory = [IO.Path]::GetDirectoryName($command.Source)
        foreach ($package in 'node_modules\@opencode\cli\package.json', 'node_modules\opencode-ai\package.json') {
            $file = Join-Path $directory $package
            if (![IO.File]::Exists($file)) { continue }
            try {
                $version = (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).version
                if ($version -match '^([12])\.') { return $Matches[1] }
            }
            catch { continue }
        }
        if ($command.Source.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) {
            $version = [Diagnostics.FileVersionInfo]::GetVersionInfo($command.Source).ProductVersion
            if ($version -match '^([12])\.') { return $Matches[1] }
        }
    }
    return ''
}

function Get-NavDefaultProfiles ([string]$UserHome, [string]$OpenCodeMajor) {
    $xdg = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $UserHome '.config' }
    $openRoot = Join-Path $xdg 'opencode'
    foreach ($spec in @(
        @{ Agent = 'Codex'; Default = (Join-Path $UserHome '.codex'); Override = $env:CODEX_HOME; Variable = 'CODEX_HOME' },
        @{ Agent = 'Claude Code'; Default = (Join-Path $UserHome '.claude'); Override = $env:CLAUDE_CONFIG_DIR; Variable = 'CLAUDE_CONFIG_DIR' },
        @{ Agent = 'OpenCode'; Default = $openRoot; Override = $env:OPENCODE_CONFIG_DIR; Variable = 'OPENCODE_CONFIG_DIR' }
    )) {
        $command = switch ($spec.Agent) {
            'Codex' { 'codex' }
            'Claude Code' { 'claude' }
            'OpenCode' { 'opencode' }
        }
        if ($spec.Override) {
            $verified = $spec.Agent -ne 'OpenCode' -or $OpenCodeMajor -in @('1', '2')
            [pscustomobject]@{ Agent = $spec.Agent; Path = $spec.Override; Activation = $(if ($verified) { 'Active' } else { 'Unverified' }); Source = $spec.Variable }
        }
        if ([IO.Directory]::Exists($spec.Default) -or (!$spec.Override -and (Get-Command $command -ErrorAction SilentlyContinue))) {
            [pscustomobject]@{ Agent = $spec.Agent; Path = $spec.Default; Activation = $(if ($spec.Override) { 'Alternate' } else { 'Active' }); Source = 'Default location' }
        }
    }
}

function Test-NavCandidate ([string]$Agent, [string]$Path) {
    $markers = switch ($Agent) {
        'Codex' { @('config.toml', 'auth.json', 'history.jsonl', 'sessions', 'AGENTS.override.md') }
        'Claude Code' { @('CLAUDE.md', 'projects', 'plugins', 'settings.local.json') }
        'OpenCode' { @('opencode.json', 'opencode.jsonc', 'tui.json', 'tui.jsonc', 'cli.json') }
    }
    foreach ($marker in $markers) {
        if (Test-Path -LiteralPath (Join-Path $Path $marker)) { return $true }
    }
    if ($Agent -eq 'Claude Code' -and (Test-Path -LiteralPath (Join-Path $Path 'settings.json'))) {
        try {
            $settings = Get-Content -LiteralPath (Join-Path $Path 'settings.json') -Raw -Encoding UTF8 -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
            return [bool]($settings.PSObject.Properties.Name | Where-Object {
                $_ -in @('permissions', 'hooks', 'enabledPlugins', 'extraKnownMarketplaces', 'statusLine', 'alwaysThinkingEnabled', 'model')
            } | Select-Object -First 1)
        }
        catch { return $false }
    }
    if ($Agent -ne 'Claude Code' -and [IO.File]::Exists((Join-Path $Path 'AGENTS.md'))) {
        return [bool](Get-NavSkillFolders (Join-Path $Path 'skills') | Select-Object -First 1)
    }
    return $false
}

function Find-NavProfile ([string]$UserHome, $Manual, [string]$OpenCodeMajor) {
    $profiles = @(Get-NavDefaultProfiles $UserHome $OpenCodeMajor)
    $roots = @($UserHome, $env:APPDATA, $env:LOCALAPPDATA, (Join-Path $UserHome '.config'), $env:XDG_CONFIG_HOME)
    foreach ($root in ($roots | Where-Object { $_ } | Select-Object -Unique)) {
        foreach ($dir in (Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue)) {
            foreach ($agent in $script:AgentNames) {
                $token = if ($agent -eq 'Claude Code') { 'claude' } else { $agent }
                if ($dir.Name.IndexOf($token, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                try { $valid = Test-NavCandidate $agent $dir.FullName }
                catch { $valid = $false }
                if ($valid) {
                    $profiles += [pscustomobject]@{ Agent = $agent; Path = $dir.FullName; Activation = 'Alternate'; Source = 'Detected by contents' }
                }
            }
        }
    }
    foreach ($item in $Manual) {
        if ($item.Agent -in $script:AgentNames) {
            $profiles += [pscustomobject]@{ Agent = $item.Agent; Path = $item.Path; Activation = 'Manual'; Source = 'Added manually' }
        }
    }
    $seen = @{}
    foreach ($profile in $profiles) {
        try { $physical = Resolve-NavPath $profile.Path }
        catch { $physical = $profile.Path; $profile.Activation = 'Unverified'; $profile.Source = $_.Exception.Message }
        $key = $profile.Agent + '|' + $physical
        if ($seen.ContainsKey($key)) {
            if ($profile.Activation -eq 'Manual' -and $seen[$key].Activation -eq 'Unverified') {
                $seen[$key].Activation = 'Manual'
                $seen[$key].Source = $profile.Source
            }
            continue
        }
        $seen[$key] = $profile
        $profile | Add-Member NoteProperty Id $key
        $profile | Add-Member NoteProperty PhysicalPath $physical
        $profile | Add-Member NoteProperty OpenCodeMajor $OpenCodeMajor
        $profile
    }
}

function Get-NavProfilePaths ($Profile, [string]$UserHome) {
    $root = $Profile.Path
    $agentsSkills = Join-Path $UserHome '.agents\skills'
    $claudeSkills = Join-Path $UserHome '.claude\skills'
    $nativeSkills = Join-Path $root 'skills'
    $paths = @{
        Instruction = (Join-Path $root 'AGENTS.md')
        Import = ''
        Override = ''
        Fallback = ''
        Roots = @($nativeSkills)
        InstallSkills = $nativeSkills
        NativeSkills = $nativeSkills
        SharedSkills = $agentsSkills
        ClaudeSkills = $claudeSkills
    }
    switch ($Profile.Agent) {
        'Codex' {
            $paths.Override = Join-Path $root 'AGENTS.override.md'
            $paths.Roots = @($agentsSkills, $nativeSkills)
            $paths.InstallSkills = Join-Path $agentsSkills 'nav-skills'
        }
        'Claude Code' { $paths.Import = Join-Path $root 'CLAUDE.md' }
        'OpenCode' {
            $paths.InstallSkills = Join-Path $nativeSkills 'nav-skills'
            if ($Profile.OpenCodeMajor -eq '1') { $paths.Roots += Join-Path $root 'skill' }
            $claudeDisabled = $env:OPENCODE_DISABLE_CLAUDE_CODE -in @('1', 'true')
            if (!$claudeDisabled -and $env:OPENCODE_DISABLE_CLAUDE_CODE_PROMPT -notin @('1', 'true')) {
                $paths.Fallback = Join-Path $UserHome '.claude\CLAUDE.md'
            }
            $compatibilityDisabled = $env:OPENCODE_DISABLE_EXTERNAL_SKILLS -in @('1', 'true')
            $claudeSkillsDisabled = $env:OPENCODE_DISABLE_CLAUDE_CODE_SKILLS -in @('1', 'true')
            if (!$compatibilityDisabled -and ($Profile.OpenCodeMajor -eq '2' -or (!$claudeDisabled -and !$claudeSkillsDisabled))) {
                $paths.Roots += $agentsSkills
                $paths.InstallSkills = Join-Path $agentsSkills 'nav-skills'
            }
            if (!$compatibilityDisabled -and !$claudeDisabled -and !$claudeSkillsDisabled) {
                $paths.Roots += $claudeSkills
            }
        }
    }
    return $paths
}

function Get-NavSkillName ([string]$Path) {
    try {
        $reader = [IO.File]::OpenText($Path)
        try {
            if ($reader.ReadLine() -cne '---') { return '' }
            for ($lineNumber = 0; $lineNumber -lt 64 -and !$reader.EndOfStream; $lineNumber++) {
                $line = $reader.ReadLine()
                if ($line -match '^---\s*$') { break }
                if ($line -cmatch '^name:\s*(?:"([a-z0-9-]+)"|''([a-z0-9-]+)''|([a-z0-9-]+))\s*(?:#.*)?$') {
                    return ($Matches.GetEnumerator() | Where-Object Key -ne 0 | Select-Object -ExpandProperty Value -First 1)
                }
            }
        }
        finally { $reader.Dispose() }
    }
    catch [IO.IOException] {}
    catch [UnauthorizedAccessException] {}
    return ''
}

function Get-NavSkillFolders ([string]$Path, [int]$Depth = 0, [switch]$ReadNames) {
    if ($Depth -gt 5 -or ![IO.Directory]::Exists($Path)) { return }
    foreach ($directory in (Get-ChildItem -LiteralPath $Path -Directory -Force -ErrorAction Stop)) {
        if ($directory.Name.StartsWith('.') -or $directory.Name -eq 'node_modules') { continue }
        $entry = Join-Path $directory.FullName 'SKILL.md'
        if ([IO.File]::Exists($entry)) {
            $declared = if ($ReadNames) { Get-NavSkillName $entry } else { '' }
            [pscustomobject]@{ Name = $directory.Name; Path = $directory.FullName; DeclaredName = $declared }
        }
        elseif (!($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Get-NavSkillFolders $directory.FullName ($Depth + 1) -ReadNames:$ReadNames
        }
    }
}

function Get-NavStatus ([string]$Hash, [string]$Expected, [string]$Source, $History, [byte[]]$Bytes, [byte[]]$LocalBytes) {
    if (!$Hash) { return 'Missing' }
    if ($Hash -eq $Expected) { return 'Up to date' }
    $localTextHash = Get-NavTextHash $LocalBytes
    if ($localTextHash -and $localTextHash -eq (Get-NavTextHash $Bytes)) { return 'Up to date' }
    if ($History | Where-Object { $_.Source -eq $Source -and $_.Hash -eq $Hash } | Select-Object -First 1) { return 'Outdated' }
    return 'Modified'
}

function New-NavChange ($Profile, [string]$Label, [string]$Source, [string]$Path, [byte[]]$Bytes, $History,
    [string]$Note = '', [bool]$Blocked = $false, [bool]$ForceApproval = $false) {
    $target = Resolve-NavPath $Path
    $localBytes = $null
    $before = ''
    if ([IO.File]::Exists($target)) {
        $localBytes = [IO.File]::ReadAllBytes($target)
        $before = Get-NavHash $localBytes
    }
    $after = Get-NavHash $Bytes
    $status = Get-NavStatus $before $after $Source $History $Bytes $localBytes
    if ([IO.Directory]::Exists($target)) { $Blocked = $true; $Note = "A directory occupies $target." }
    if ([IO.Path]::GetFileName($target) -ne [IO.Path]::GetFileName($Path)) {
        $Blocked = $true
        $Note = "This file links to a different filename at $target."
    }
    $needsApproval = ($status -eq 'Modified') -or ($ForceApproval -and $before -and $status -ne 'Up to date')
    [pscustomobject]@{
        Profile = $Profile.Id; Agent = $Profile.Agent; Label = $Label; Source = $Source; Path = $target; LogicalPath = $Path
        Before = $before; After = $after; Bytes = $Bytes; Status = $status; Note = $Note; Blocked = $Blocked
        Approval = $needsApproval; ConfirmPersonal = $false; Requested = $true; Overrides = @()
        Affected = @($Profile.Id); Aliases = @($Path)
    }
}

function Get-NavImportBytes ([string]$Path) {
    $path = Resolve-NavPath $Path
    if (![IO.File]::Exists($path)) {
        return [pscustomobject]@{ Bytes = [Text.Encoding]::UTF8.GetBytes("@AGENTS.md`r`n"); Changed = $true }
    }
    $bytes = [IO.File]::ReadAllBytes($path)
    $encoding = [Text.UTF8Encoding]::new($false, $true)
    $offset = 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { $offset = 3 }
    $text = $encoding.GetString($bytes, $offset, $bytes.Length - $offset)
    if ($text.Contains([char]0)) { throw "Unsupported CLAUDE.md encoding at $path. Save it as UTF-8 and refresh." }
    $fence = ''
    $visibleText = $text -replace '(?s)<!--.*?(?:-->|$)', ''
    foreach ($line in ($visibleText -split '\r?\n')) {
        if ($line -match '^ {0,3}(~{3,}|`{3,})(.*)$') {
            if (!$fence) { $fence = $Matches[1] }
            elseif ($Matches[1][0] -eq $fence[0] -and $Matches[1].Length -ge $fence.Length -and !$Matches[2].Trim()) { $fence = '' }
            continue
        }
        $plain = $line -replace '(`+).*?\1', ''
        if (!$fence -and $plain -notmatch '^(?: {4}|\t)' -and $plain -match '(?:^|\s)@(?:\./)?AGENTS\.md(?:\s|$)') {
            return [pscustomobject]@{ Bytes = $bytes; Changed = $false }
        }
    }
    if ($fence) { throw "Close the Markdown code fence in $path before adding the import." }
    $newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $separator = if (!$text -or $text.EndsWith($newline)) { '' } else { $newline }
    $suffix = $encoding.GetBytes($separator + '@AGENTS.md' + $newline)
    return [pscustomobject]@{ Bytes = [byte[]]($bytes + $suffix); Changed = $true }
}

function Get-NavVariant ([string]$Hash, $Payload, $History, [string]$Path) {
    if (!$Hash) { return 'Missing' }
    if ($Payload -and $Path) {
        $textHash = Get-NavTextHash ([IO.File]::ReadAllBytes($Path))
        if ($textHash -and $Payload.VariantAliases.ContainsKey($textHash)) { return $Payload.VariantAliases[$textHash] }
    }
    foreach ($variant in 'Public', 'Personal') {
        $source = $variant.ToLowerInvariant() + '/AGENTS.md'
        if (($Payload -and $Hash -eq $Payload.Hashes[$source]) -or ($History | Where-Object { $_.Source -eq $source -and $_.Hash -eq $Hash } | Select-Object -First 1)) {
            return $variant
        }
    }
    return 'Custom / unknown'
}

function Get-NavInstalled ($Paths, $Payload, $History) {
    foreach ($path in @($Paths.Override, $Paths.Instruction, $Paths.Import, $Paths.Fallback)) {
        if (!$path) { continue }
        $target = Resolve-NavPath $path
        $hash = Get-NavFileHash $target
        if (!$hash) { continue }
        if ($path -eq $Paths.Override -and !([IO.File]::ReadAllText($target).Trim())) { continue }
        if ($path -eq $Paths.Instruction -and $Paths.Import -and !(Test-Path -LiteralPath $Paths.Import -PathType Leaf)) {
            return (Get-NavVariant $hash $Payload $History $target) + ' (import missing)'
        }
        if ($path -eq $Paths.Instruction -and $Paths.Import) {
            try { $missingImport = (Get-NavImportBytes $Paths.Import).Changed }
            catch { return (Get-NavVariant $hash $Payload $History $target) + ' (import unverified)' }
            if ($missingImport) { return (Get-NavVariant $hash $Payload $History $target) + ' (import missing)' }
        }
        $variant = Get-NavVariant $hash $Payload $History $target
        if ($path -eq $Paths.Override) { return "$variant (override)" }
        if ($path -eq $Paths.Fallback) { return "$variant (Claude fallback)" }
        return $variant
    }
    return 'Missing'
}

function Get-NavInventory ($Profiles, $Payload, $History, [string]$UserHome) {
    $skillIndex = @{}
    foreach ($profile in $Profiles) {
        $profile | Add-Member NoteProperty Paths $null -Force
        $profile | Add-Member NoteProperty Installed 'Unknown' -Force
        $profile | Add-Member NoteProperty DefaultVariant '' -Force
        $profile | Add-Member NoteProperty ManagedVariant 'Unknown' -Force
        $profile | Add-Member NoteProperty Issue '' -Force
        try {
            $paths = Get-NavProfilePaths $profile $UserHome
            $profile.Paths = $paths
            $profile.Installed = Get-NavInstalled $paths $Payload $History
            $target = Resolve-NavPath $paths.Instruction
            $variant = Get-NavVariant (Get-NavFileHash $target) $Payload $History $target
            $profile.ManagedVariant = $variant
            if ($variant -eq 'Missing' -and $paths.Import) {
                $importTarget = Resolve-NavPath $paths.Import
                $standalone = Get-NavVariant (Get-NavFileHash $importTarget) $Payload $History $importTarget
                if ($standalone -in @('Public', 'Personal')) { $variant = $standalone }
            }
            $profile.DefaultVariant = switch ($variant) {
                'Public' { 'Public' }
                'Personal' { 'Personal' }
                default { '' }
            }
            if (!$Payload) { continue }
            foreach ($root in $paths.Roots) {
                $physical = Resolve-NavPath $root
                if (!$skillIndex.ContainsKey($physical)) { $skillIndex[$physical] = @(Get-NavSkillFolders $physical -ReadNames) }
            }
        }
        catch { $profile.Issue = $_.Exception.Message }
    }
    return $skillIndex
}

function Get-NavSkillAlternates ($Profile, [string]$Skill, [string]$Destination, $SkillIndex) {
    $target = Resolve-NavPath $Destination
    foreach ($root in $Profile.Paths.Roots) {
        $physical = Resolve-NavPath $root
        $rank = 0
        if ($Profile.Agent -eq 'OpenCode' -and $Profile.OpenCodeMajor -eq '2') {
            if ($root -eq $Profile.Paths.NativeSkills) { $rank = 3 }
            elseif ($root -eq $Profile.Paths.SharedSkills) { $rank = 2 }
            elseif ($root -eq $Profile.Paths.ClaudeSkills) { $rank = 1 }
        }
        foreach ($folder in $SkillIndex[$physical]) {
            if ($Profile.Agent -eq 'Claude Code' -and [IO.Path]::GetDirectoryName($folder.Path) -ne $physical) { continue }
            $prefixed = $folder.Name -ceq "nav-skills-$skill"
            $claudeFolder = $Profile.Agent -eq 'Claude Code' -or $root -eq $Profile.Paths.ClaudeSkills
            $usesDeclaredName = $Profile.Agent -ne 'OpenCode' -or $Profile.OpenCodeMajor -eq '1'
            $matchesName = $usesDeclaredName -and $folder.DeclaredName -ceq $Skill
            if ($folder.Name -cne $Skill -and !($prefixed -and $claudeFolder) -and !$matchesName) { continue }
            $logical = Join-Path $root $folder.Path.Substring($physical.TrimEnd('\').Length + 1)
            $entry = Resolve-NavPath (Join-Path $logical 'SKILL.md')
            if ($entry -ne $target) {
                $alias = $prefixed -and $Profile.Agent -eq 'OpenCode' -and $Profile.OpenCodeMajor -eq '2'
                [pscustomobject]@{ Path = $logical; Physical = (Resolve-NavPath $logical); Entry = $entry; Rank = $rank; Alias = $alias }
            }
        }
        if ($Profile.Agent -eq 'OpenCode' -and $Profile.OpenCodeMajor -eq '2') {
            $flat = Join-Path $root ($Skill + '.md')
            if ([IO.File]::Exists($flat)) {
                $entry = Resolve-NavPath $flat
                if ($entry -ne $target) { [pscustomobject]@{ Path = $flat; Physical = $entry; Entry = $entry; Rank = $rank; Alias = $false } }
            }
        }
    }
}

function Get-NavPlan ($Profile, [string]$Variant, $Payload, $History, $SkillIndex, $Profiles) {
    if ($Profile.Issue -or !$Profile.Paths) { return }
    $paths = $Profile.Paths
    $unverified = $Profile.Activation -eq 'Unverified'
    $note = ''
    $override = $false
    if ($paths.Override) {
        $overridePath = Resolve-NavPath $paths.Override
        $override = [IO.File]::Exists($overridePath) -and [bool][IO.File]::ReadAllText($overridePath).Trim()
        if ($override) { $note = "Effective instructions are loaded from $($paths.Override)." }
    }
    if ($paths.Fallback -and [IO.File]::Exists($paths.Fallback) -and ![IO.File]::Exists($paths.Instruction)) {
        $note = "Installing AGENTS.md takes precedence over the Claude fallback at $($paths.Fallback)."
    }
    if ($unverified) { $note = $Profile.Source }
    $explicit = $Variant -in @('Public', 'Personal')
    $variantForDisplay = if ($explicit) { $Variant } elseif ($Profile.Installed -like 'Personal*') { 'Personal' } else { 'Public' }
    $source = $variantForDisplay.ToLowerInvariant() + '/AGENTS.md'
    $instruction = New-NavChange $Profile 'Instructions' $source $paths.Instruction $Payload.Files[$source] $History $note ($override -or !$explicit -or $unverified)
    $instruction.Requested = $explicit
    $instruction.ConfirmPersonal = $Variant -eq 'Personal'
    if ($paths.Override) { $instruction.Overrides = @($paths.Override) }
    if (!$explicit) { $instruction.Note = ('Choose an instruction variant before changing this file. ' + $instruction.Note).Trim() }
    if ($instruction.Status -eq 'Modified') {
        $priorVariant = Get-NavVariant $instruction.Before $Payload $History $instruction.Path
        if ($priorVariant -in @('Personal', 'Public') -and $priorVariant -ne $variantForDisplay) {
            $instruction.Status = "Switch from $priorVariant"
            $instruction.Approval = $false
        }
    }
    $items = @($instruction)
    if ($paths.Import) {
        $actualImport = Resolve-NavPath $paths.Import
        $sameFolder = [IO.Path]::GetDirectoryName($actualImport) -eq [IO.Path]::GetDirectoryName($instruction.Path)
        $importNote = 'Loads the adjacent AGENTS.md in Claude Code.'
        $importBlocked = !$sameFolder
        try { $import = Get-NavImportBytes $paths.Import }
        catch {
            $import = @{ Bytes = [byte[]]@() }
            $importBlocked = $true
            $importNote = $_.Exception.GetBaseException().Message
        }
        if (!$sameFolder) { $importNote = 'The CLAUDE.md link resolves outside the managed instruction directory.' }
        if ([IO.File]::Exists($actualImport) -and (Get-NavVariant (Get-NavFileHash $actualImport) $Payload $History $actualImport) -in @('Personal', 'Public')) {
            $import.Bytes = [Text.Encoding]::UTF8.GetBytes("@AGENTS.md`r`n")
            $importNote = 'Replaces the standalone nav-skills policy with its import.'
        }
        $instruction.Blocked = $instruction.Blocked -or $importBlocked
        if ($importBlocked) { $instruction.Note = ($instruction.Note + ' ' + $importNote).Trim() }
        $link = New-NavChange $Profile 'Claude import' '' $paths.Import $import.Bytes $History $importNote $instruction.Blocked $true
        $link.Requested = $explicit
        $link.ConfirmPersonal = $instruction.ConfirmPersonal
        $link | Add-Member NoteProperty DependsOn $instruction.Path
        $requiredHash = if ($instruction.Status -eq 'Up to date') { $instruction.Before } else { $instruction.After }
        $link | Add-Member NoteProperty DependsOnHash $requiredHash
        $items += $link
    }
    $skillNote = ''
    $skillsBlocked = $unverified
    if ($unverified) { $skillNote = $Profile.Source }
    elseif ($Profile.Agent -ne 'Claude Code' -and [IO.File]::Exists((Join-Path $paths.InstallSkills 'SKILL.md'))) {
        $skillsBlocked = $true
        $skillNote = "The grouping folder is already a skill: $($paths.InstallSkills)\SKILL.md"
    }
    foreach ($skill in $Payload.Skills) {
        $directoryName = if ($Profile.Agent -eq 'Claude Code') { "nav-skills-$skill" } else { $skill }
        $folder = Join-Path $paths.InstallSkills $directoryName
        $note = $skillNote
        $preferredEntry = ''
        $alternates = @(Get-NavSkillAlternates $Profile $skill (Join-Path $folder 'SKILL.md') $SkillIndex)
        $copies = @($alternates | Where-Object { !$_.Alias })
        if ($copies.Count) { $note = ($note + ' Other copies: ' + (($copies.Entry | Select-Object -Unique) -join ' | ')).Trim() }
        $aliases = @($alternates | Where-Object Alias)
        if ($aliases.Count) {
            $note = ($note + " OpenCode also sees nav-skills-${skill} as a separate ID: " + (($aliases.Entry | Select-Object -Unique) -join ' | ')).Trim()
        }
        if ($Profile.Agent -eq 'OpenCode' -and $Profile.OpenCodeMajor -eq '2' -and $copies.Count) {
            $targetRank = if ($paths.InstallSkills -eq (Join-Path $paths.NativeSkills 'nav-skills')) { 3 } else { 2 }
            $rank = ($copies | Measure-Object -Property Rank -Maximum).Maximum
            if ($rank -gt $targetRank) {
                $preferred = @($copies | Where-Object Rank -eq $rank | Select-Object -ExpandProperty Entry -Unique)
                if ($preferred.Count -eq 1) {
                    $preferredEntry = $preferred[0]
                    $note += " OpenCode prefers $preferredEntry among the detected global paths."
                }
            }
            elseif ($rank -eq $targetRank) { $note += ' OpenCode has another copy in a source with the same precedence.' }
        }
        $entries = @($Payload.Files.Keys | Where-Object { $_.StartsWith($skill + '/') } | Sort-Object)
        foreach ($entry in $entries) {
            $relative = $entry.Substring($skill.Length + 1)
            $target = Join-Path $folder $relative
            $label = if ($relative -eq 'SKILL.md') { $skill } else { "$skill / $relative" }
            $details = if ($relative -eq 'SKILL.md') { $note } else { $skillNote }
            $change = New-NavChange $Profile $label $entry $target $Payload.Files[$entry] $History $details $skillsBlocked
            if ($relative -eq 'SKILL.md') {
                $change | Add-Member NoteProperty Skill $skill
                $change | Add-Member NoteProperty Alternates $alternates
                $change | Add-Member NoteProperty PreferredEntry $preferredEntry
            }
            $items += $change
        }
    }
    foreach ($item in $items) {
        foreach ($other in $Profiles) {
            if ($other.Id -eq $Profile.Id -or !$other.Paths -or $other.Issue) { continue }
            if ($item.Source -and $item.Source -notin @('public/AGENTS.md', 'personal/AGENTS.md')) {
                foreach ($root in $other.Paths.Roots) {
                    $physical = Resolve-NavPath $root
                    if ($item.Path.StartsWith($physical.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -or
                        $item.LogicalPath.StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
                        $item.Affected += $other.Id
                        break
                    }
                    if ($SkillIndex.ContainsKey($physical)) {
                        foreach ($skillFolder in $SkillIndex[$physical]) {
                            $skillPhysical = Resolve-NavPath $skillFolder.Path
                            if ($item.Path.StartsWith($skillPhysical.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
                                $item.Affected += $other.Id
                                break
                            }
                        }
                    }
                    if ($other.Id -in $item.Affected) { break }
                }
            }
            else {
                $otherPaths = @($other.Paths.Instruction, $other.Paths.Import)
                if (![IO.File]::Exists($other.Paths.Instruction)) { $otherPaths += $other.Paths.Fallback }
                foreach ($otherPath in ($otherPaths | Where-Object { $_ })) {
                    if ($item.Path -eq (Resolve-NavPath $otherPath)) { $item.Affected += $other.Id; break }
                }
            }
        }
    }
    return $items
}

function Merge-NavPlan ($Items) {
    $seen = @{}
    $ordered = @()
    foreach ($item in $Items) {
        if (!$item.Requested) { continue }
        if ($seen.ContainsKey($item.Path)) {
            $first = $seen[$item.Path]
            $first.Affected = @($first.Affected + $item.Affected | Select-Object -Unique)
            $first.Aliases = @($first.Aliases + $item.Aliases | Select-Object -Unique)
            $first.Overrides = @($first.Overrides + $item.Overrides | Select-Object -Unique)
            if ($first.After -ne $item.After) {
                $first.Blocked = $true
                $first.Status = 'Conflict'
                $first.Note = 'The selected profiles request different content at the same destination.'
            }
            elseif ($first.Before -ne $item.Before) {
                $first.Blocked = $true
                $first.Status = 'Conflict'
                $first.Note = 'The destination changed while comparing profiles. Refresh to inspect it.'
            }
            elseif ($item.Blocked) { $first.Blocked = $true; $first.Note = $item.Note }
            elseif (!$first.Blocked -and $item.Note -and $item.Note -ne $first.Note) {
                $first.Note = (@($first.Note, $item.Note) | Where-Object { $_ }) -join ' '
            }
            $first.Approval = $first.Approval -or $item.Approval
            $first.ConfirmPersonal = $first.ConfirmPersonal -or $item.ConfirmPersonal
        }
        else {
            $copy = $item.PSObject.Copy()
            $seen[$item.Path] = $copy
            $ordered += $copy
        }
    }
    return $ordered
}

function Read-NavDuplicateFiles ([string]$Path) {
    if ((Resolve-NavPath $Path) -ne $Path) { throw 'The old copy uses a filesystem link.' }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'The old copy is a filesystem link.' }
    $files = @{}
    if (!$item.PSIsContainer) {
        $files['.'] = Get-NavFileHash $Path
        return $files
    }
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Path)
    while ($pending.Count) {
        $entries = @(Get-ChildItem -LiteralPath ($pending.Pop()) -Force -ErrorAction Stop)
        foreach ($entry in $entries) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'The old copy contains a filesystem link.' }
            if ($entry.Name -eq '.git') { throw 'The old copy contains Git repository metadata. Review it separately.' }
            $relative = $entry.FullName.Substring($Path.Length + 1).Replace('\', '/')
            if ($entry.PSIsContainer) {
                $files.Add($relative + '/', 'directory')
                $pending.Push($entry.FullName)
            }
            else {
                $files.Add($relative, (Get-NavFileHash $entry.FullName))
            }
        }
    }
    return $files
}

function Test-NavPathInRoot ([string]$Path, [string]$Root) {
    return $Path -eq $Root -or $Path.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-NavSkillLinkTargets ($Roots) {
    $visited = @{}
    $pending = [Collections.Generic.Queue[object]]::new()
    foreach ($root in $Roots) { $pending.Enqueue(@{ Path = $root; Depth = 0 }) }
    while ($pending.Count) {
        $node = $pending.Dequeue()
        $directory = Resolve-NavPath $node.Path
        if ($directory -ne $node.Path) { $directory }
        if (!$directory -or $visited.ContainsKey($directory) -or ![IO.Directory]::Exists($directory)) { continue }
        $visited[$directory] = $true
        foreach ($entry in (Get-ChildItem -LiteralPath $directory -Force -ErrorAction Stop)) {
            if ($entry.Name.StartsWith('.') -or $entry.Name -eq 'node_modules') { continue }
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { Resolve-NavPath $entry.FullName }
            elseif ($entry.PSIsContainer -and $node.Depth -lt 5) {
                $pending.Enqueue(@{ Path = $entry.FullName; Depth = $node.Depth + 1 })
            }
        }
    }
}

function Get-NavDeletePlan ($Profiles, $Plans, $SelectedIds, $Batch) {
    $candidates = @{}
    $consumers = @{}
    $aliases = @{}
    $destinations = @{}
    $changes = @{}
    foreach ($item in $Batch) { $changes[$item.Path] = $item }
    foreach ($profile in $Profiles) {
        foreach ($item in $Plans[$profile.Id]) {
            if (!$item.PSObject.Properties['Skill']) { continue }
            $destinations[[IO.Path]::GetDirectoryName($item.Path)] = $true
            foreach ($alternate in $item.Alternates) {
                if ($alternate.Physical -ne $alternate.Path -or $alternate.Alias) { $aliases[$alternate.Physical] = $true }
                if ($alternate.Alias) { continue }
                if (!$consumers.ContainsKey($alternate.Physical)) { $consumers[$alternate.Physical] = @{} }
                $consumers[$alternate.Physical][$profile.Id + '|' + $item.Skill] = $item
                if ($SelectedIds[$profile.Id] -and !$candidates.ContainsKey($alternate.Physical)) {
                    $candidates[$alternate.Physical] = $alternate
                }
            }
        }
    }
    if (!$candidates.Count) { return }
    $roots = @(foreach ($profile in $Profiles) { if ($profile.Paths) { $profile.Paths.Roots } })
    $linkError = ''
    try { $links = @(Get-NavSkillLinkTargets $roots) }
    catch { $linkError = $_.Exception.GetBaseException().Message }
    foreach ($path in ($candidates.Keys | Sort-Object)) {
        $reason = ''
        $fingerprint = ''
        $replacements = @{}
        $sourceRoots = @()
        $alternate = $candidates[$path]
        $affected = $consumers[$path]
        $skill = ($affected.Values | Select-Object -First 1).Skill
        try {
            if ($destinations.Keys | Where-Object { Test-NavPathInRoot $_ $path } | Select-Object -First 1) {
                throw 'This path contains the managed copy for a detected profile.'
            }
            if ($aliases.ContainsKey($path)) { throw 'A detected profile can also discover this copy through an alias or filesystem link.' }
            if ($linkError) { throw "Could not check skill links. $linkError" }
            if ($links | Where-Object { (Test-NavPathInRoot $_ $path) -or (Test-NavPathInRoot $path $_) } | Select-Object -First 1) {
                throw 'Another skill path links to this copy or its folder.'
            }
            foreach ($profile in $Profiles) {
                if (!$profile.Paths) { continue }
                foreach ($root in $profile.Paths.Roots) {
                    $resolved = Resolve-NavPath $root
                    if (Test-NavPathInRoot $resolved $path) { throw 'The old copy contains a skill discovery directory.' }
                    if (Test-NavPathInRoot $path $resolved) { $sourceRoots += $resolved }
                    if ($profile.Issue -and (Test-NavPathInRoot $path $resolved)) {
                        throw 'Could not verify a replacement for a profile that can read this copy.'
                    }
                }
            }
            if (!$sourceRoots.Count) { throw 'The old copy is outside the detected skill discovery directories.' }
            foreach ($entry in $affected.Values) {
                $profileFiles = @($Plans[$entry.Profile] | Where-Object { $_.Source -like "$skill/*" })
                if ($entry.Skill -cne $skill -or $entry.Path -eq $alternate.Entry -or !$profileFiles.Count) {
                    throw 'Could not verify a distinct replacement for each affected profile.'
                }
                foreach ($file in $profileFiles) {
                    if ($file.Blocked -or ($file.Status -ne 'Up to date' -and
                        (!$changes.ContainsKey($file.Path) -or $changes[$file.Path].Blocked -or $changes[$file.Path].After -ne $file.After))) {
                        throw 'An affected profile needs a verified replacement. Include it in this sync if it uses a separate install path.'
                    }
                    $replacements[$file.LogicalPath] = $file
                }
            }
            $fingerprint = Get-NavDuplicateFingerprint (Read-NavDuplicateFiles $path)
        }
        catch { $reason = $_.Exception.GetBaseException().Message }
        [pscustomobject]@{
            Path = $path; Affected = @($affected.Values | Select-Object -ExpandProperty Profile | Sort-Object -Unique)
            Skill = $skill; Fingerprint = $fingerprint; Reason = $reason; Replacements = @($replacements.Values)
            Roots = @($roots | Select-Object -Unique); SourceRoots = @($sourceRoots | Select-Object -Unique)
            ManagedEntries = @($affected.Values | Select-Object -ExpandProperty Path -Unique)
            PreferredBy = @($affected.Values | Where-Object PreferredEntry -eq $alternate.Entry | Select-Object -ExpandProperty Profile)
        }
    }
}

function Get-NavDeletableFiles ([string]$Path, [bool]$Directory, $Files) {
    foreach ($relative in $Files.Keys) {
        if ($relative.EndsWith('/')) { continue }
        $file = if ($Directory) { Join-Path $Path $relative.Replace('/', '\') } else { $Path }
        if ((Resolve-NavPath $file) -ne $file) { throw 'A file in the old copy became a filesystem link.' }
        try {
            $probe = [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
            $probe.Dispose()
        }
        catch [IO.IOException] { throw "Could not get exclusive access to $relative. Close any app using the old copy and try again." }
        [pscustomobject]@{ Path = $file; Hash = $Files[$relative]; Relative = $relative; Attributes = [IO.File]::GetAttributes($file) }
    }
}

function Invoke-NavDeletes ($Duplicates, $SyncResults, [bool]$Confirmed) {
    if (!$Confirmed -or !$Duplicates) { return }
    $failedWrites = @{}
    foreach ($result in $SyncResults) { if ($result.Result -ne 'Verified') { $failedWrites[$result.Path] = $true } }
    $linkError = ''
    try { $links = @(Get-NavSkillLinkTargets ($Duplicates.Roots | Select-Object -Unique)) }
    catch { $linkError = $_.Exception.GetBaseException().Message }
    foreach ($duplicate in $Duplicates) {
        $path = $duplicate.Path
        $staged = ''
        $deleteStarted = $false
        $readOnly = @{}
        try {
            if ($duplicate.Reason) { throw $duplicate.Reason }
            if (!$duplicate.Replacements.Count) { throw 'No replacement was included in the reviewed deletion.' }
            if ($linkError) { throw "Could not check skill links. $linkError" }
            if ($links | Where-Object { (Test-NavPathInRoot $_ $path) -or (Test-NavPathInRoot $path $_) } | Select-Object -First 1) {
                throw 'Another skill path links to this copy or its folder. The old copy stays in place.'
            }
            foreach ($replacement in $duplicate.Replacements) {
                if ($failedWrites.ContainsKey($replacement.Path) -or (Resolve-NavPath $replacement.LogicalPath) -ne $replacement.Path) {
                    throw 'A replacement could not be verified. The old copy stays in place.'
                }
                $bytes = [IO.File]::ReadAllBytes($replacement.Path)
                if ((Get-NavStatus (Get-NavHash $bytes) $replacement.After $replacement.Source @() $replacement.Bytes $bytes) -ne 'Up to date') {
                    throw 'A replacement could not be verified. The old copy stays in place.'
                }
            }
            $roots = @($duplicate.SourceRoots | Where-Object { $path -ne $_ -and (Test-NavPathInRoot $path $_) })
            if (!$roots.Count -or (Resolve-NavPath $path) -ne $path) { throw 'The old path moved outside its reviewed skill directory.' }
            $reviewedFiles = Read-NavDuplicateFiles $path
            if ((Get-NavDuplicateFingerprint $reviewedFiles) -ne $duplicate.Fingerprint) {
                throw 'The old copy changed after review. Refresh before approving its removal.'
            }
            $parent = [IO.Path]::GetDirectoryName($path)
            $temporary = Join-Path $parent ('.nav-skills-delete-' + [guid]::NewGuid().ToString('N'))
            $directory = [IO.Directory]::Exists($path)
            $null = Get-NavDeletableFiles $path $directory $reviewedFiles
            if ($directory) { [IO.Directory]::Move($path, $temporary) }
            else { [IO.File]::Move($path, $temporary) }
            $staged = $temporary
            $stagedFiles = Read-NavDuplicateFiles $staged
            if ((Resolve-NavPath $staged) -ne $staged -or
                !($roots | Where-Object { $staged -ne $_ -and (Test-NavPathInRoot $staged $_) }) -or
                (Get-NavDuplicateFingerprint $stagedFiles) -ne $duplicate.Fingerprint) {
                throw 'The old copy could not be verified before deletion.'
            }
            $deletable = @(Get-NavDeletableFiles $staged $directory $stagedFiles)
            foreach ($file in $deletable) {
                if ($file.Attributes -band [IO.FileAttributes]::ReadOnly) { $readOnly[$file.Path] = $file.Attributes }
            }
            foreach ($file in $readOnly.Keys) {
                [IO.File]::SetAttributes($file, ($readOnly[$file] -band (-bnot [IO.FileAttributes]::ReadOnly)))
            }
            $deleteStarted = $true
            # Delete only the reviewed paths. A file created in the staging folder must not be picked up by recursive deletion.
            foreach ($file in $deletable) {
                if ((Resolve-NavPath $file.Path) -ne $file.Path) { throw 'A file in the old copy became a filesystem link.' }
                if ((Get-NavFileHash $file.Path) -ne $file.Hash) { throw "A file in the old copy changed before deletion: $($file.Relative)" }
                [IO.File]::Delete($file.Path)
            }
            if ($directory) {
                foreach ($relative in ($stagedFiles.Keys | Where-Object { $_.EndsWith('/') } | Sort-Object Length -Descending)) {
                    $folder = Join-Path $staged $relative.TrimEnd('/').Replace('/', '\')
                    if ((Resolve-NavPath $folder) -ne $folder) { throw 'A directory in the old copy became a filesystem link.' }
                    [IO.Directory]::Delete($folder)
                }
                [IO.Directory]::Delete($staged)
            }
            [pscustomobject]@{ Path = $path; Result = 'Deleted'; Message = 'Removed the old copy after verifying its replacement.'; Backup = '' }
        }
        catch {
            $failure = $_.Exception.GetBaseException().Message
            foreach ($file in $readOnly.Keys) {
                try {
                    if ([IO.File]::Exists($file) -and (Resolve-NavPath $file) -eq $file) {
                        [IO.File]::SetAttributes($file, $readOnly[$file])
                    }
                }
                catch { $failure += " Could not restore file attributes at $file." }
            }
            if ($staged -and (Test-Path -LiteralPath $staged)) {
                try {
                    if ((Resolve-NavPath $path) -ne $path -or (Resolve-NavPath $staged) -ne $staged -or (Test-Path -LiteralPath $path)) {
                        throw 'The original path is occupied or has changed.'
                    }
                    if ([IO.Directory]::Exists($staged)) { [IO.Directory]::Move($staged, $path) }
                    else { [IO.File]::Move($staged, $path) }
                    $failure += if ($deleteStarted) { ' Any remaining files were moved back to the original path.' }
                                else { ' The old copy was moved back to its original path.' }
                }
                catch { $failure += " Check the remaining files at $staged." }
            }
            [pscustomobject]@{ Path = $path; Result = 'Failed'; Message = $failure; Backup = '' }
        }
    }
}

function Invoke-NavSync ($Items, [bool]$Approved) {
    $failed = @{}
    $run = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $backupRoot = Join-Path $script:StateRoot ('backups\' + $run)
    $number = 0
    foreach ($item in $Items) {
        if (!$item.Requested -or $item.Status -eq 'Up to date') { continue }
        $backup = ''
        $temp = ''
        try {
            if ($item.Blocked) { throw $item.Note }
            if ($item.PSObject.Properties['DependsOn'] -and ($failed.ContainsKey($item.DependsOn) -or
                (Get-NavFileHash $item.DependsOn) -ne $item.DependsOnHash)) {
                throw 'The adjacent AGENTS.md could not be verified.'
            }
            if ($item.Approval -and !$Approved) { throw 'Replacement was not approved.' }
            if ($item.ConfirmPersonal -and !$Approved) { throw 'The Controversial version was not approved.' }
            foreach ($overridePath in $item.Overrides) {
                if ([IO.File]::Exists($overridePath) -and [IO.File]::ReadAllText($overridePath).Trim()) {
                    throw "A Codex override appeared after review at $overridePath. Refresh to inspect it."
                }
            }
            foreach ($alias in $item.Aliases) {
                if ((Resolve-NavPath $alias) -ne $item.Path) { throw 'The destination moved after review. Refresh to inspect it.' }
            }
            if ((Get-NavFileHash $item.Path) -ne $item.Before) { throw 'The file changed after review. Refresh to inspect it.' }
            $parent = [IO.Path]::GetDirectoryName($item.Path)
            [void][IO.Directory]::CreateDirectory($parent)
            $temp = Join-Path $parent ('.nav-skills-' + [guid]::NewGuid() + '.tmp')
            if ($item.Approval) {
                $number++
                $backupDirectory = Join-Path $backupRoot $number
                [void][IO.Directory]::CreateDirectory($backupDirectory)
                $backup = Join-Path $backupDirectory ([IO.Path]::GetFileName($item.Path))
                [IO.File]::Copy($item.Path, $backup)
                if ((Get-NavFileHash $backup) -ne $item.Before) { throw 'Could not verify the backup. The destination was left alone.' }
                $receipt = @{ OriginalPath = $item.Path; SHA256 = $item.Before }
                [IO.File]::WriteAllText((Join-Path $backupDirectory 'restore.json'), ($receipt | ConvertTo-Json))
            }
            [IO.File]::WriteAllBytes($temp, $item.Bytes)
            if ((Get-NavFileHash $item.Path) -ne $item.Before) { throw 'The file changed while preparing the write. Refresh to inspect it.' }
            if ($item.Before) { [IO.File]::Replace($temp, $item.Path, [NullString]::Value) }
            else { [IO.File]::Move($temp, $item.Path) }
            if ((Get-NavFileHash $item.Path) -ne $item.After) { throw 'The written file failed verification.' }
            [pscustomobject]@{ Path = $item.Path; Result = 'Verified'; Message = 'SHA-256 matched'; Backup = $backup; Source = $item.Source; Hash = $item.After }
        }
        catch {
            $failed[$item.Path] = $true
            [pscustomobject]@{ Path = $item.Path; Result = $(if ($item.Blocked) { 'Skipped' } else { 'Failed' }); Message = $_.Exception.Message; Backup = $backup; Source = ''; Hash = '' }
        }
        finally { if ($temp -and [IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue } }
    }
}
