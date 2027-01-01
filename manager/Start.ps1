& {
    param([string]$Revision)

    $ErrorActionPreference = 'Stop'
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or [Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
        throw 'Open Windows PowerShell 5.1 to start nav-skills Manager. If your host uses MTA, start powershell.exe -STA.'
    }
    if ($PSScriptRoot -and [IO.File]::Exists((Join-Path $PSScriptRoot 'Window.xaml'))) {
        & ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'App.ps1')))) -Directory $PSScriptRoot -Revision $Revision
        return
    }
    if ($Revision -and $Revision -notmatch '^[a-f0-9]{40}$') { throw 'A valid GitHub revision is required.' }
    $source = if ($Revision) { $Revision } else { 'main' }

    $directory = Join-Path ([IO.Path]::GetTempPath()) ('nav-skills-manager-' + [guid]::NewGuid())
    [void][IO.Directory]::CreateDirectory($directory)
    try {
        foreach ($name in 'Core.ps1', 'App.ps1', 'Window.xaml') {
            $url = "https://raw.githubusercontent.com/navidesma/nav-skills/$source/manager/$name"
            Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 25 -OutFile (Join-Path $directory $name)
        }
        & ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $directory 'App.ps1')))) -Directory $directory -Revision $Revision
    }
    finally {
        foreach ($name in 'Core.ps1', 'App.ps1', 'Window.xaml') {
            $path = Join-Path $directory $name
            if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        }
        [IO.Directory]::Delete($directory)
    }
} @args
