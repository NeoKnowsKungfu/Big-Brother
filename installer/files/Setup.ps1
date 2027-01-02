# Installs Tank and Big Brother into Pyreal's plugin shelf, the list on its Plugins screen; and, where there is
# no Pyreal new enough for them, offers to download and unpack the Pyreal they were made for.
# Run by the Big Brother Setup .cmd (I to install, U to undo, which puts the shelf back as it was before the first install.
# It changes only %APPDATA%\Pyreal\plugin-shelf, navigation-hints.tsv (the portals Pyreal's travel knows)
# and the plugins in %APPDATA%\Pyreal\plugins, and copies Big Brother's data folder to its new id's,
# and copies what it changes to a backup folder first.
param([switch]$Undo)

$ErrorActionPreference = 'Stop'
$Root    = Join-Path $env:APPDATA 'Pyreal'
$Shelf   = Join-Path $Root 'plugin-shelf'
$Loose   = Join-Path $Root 'plugins'
$Record  = Join-Path $Shelf 'installed.json'
$Ids     = @('com.cyberchrist.tank', 'com.cyberchrist.bigbrother')
# Tank's id before it could update from Pyreal's Plugins screen: taken off the list, its data carried over by the setup.
$OldIds  = @('network.dereth.tank')
$Backups = Join-Path $env:USERPROFILE 'Pyreal plugin backups'
$Backup  = Join-Path $Backups (Get-Date -Format 'yyyy-MM-dd HHmmss')
$Hints   = Join-Path $Root 'navigation-hints.tsv'
$Utf8    = New-Object System.Text.UTF8Encoding($false)

# One line of the tick list: a green tick (or yellow !), the text, and any detail in grey.
# (The marks are written as character codes: Windows PowerShell reads this file in the old code page.)
$Tick  = [string][char]0x221A
$Rule  = '  ' + ([string][char]0x2500 * 73)
function Good($text, $detail = '') {
    Write-Host "   $Tick  " -ForegroundColor Green -NoNewline
    Write-Host $text -NoNewline
    if ($detail -ne '') { Write-Host "   $detail" -ForegroundColor DarkGray } else { Write-Host '' }
}
function Warn($text) {
    Write-Host '   !  ' -ForegroundColor Yellow -NoNewline
    Write-Host $text -ForegroundColor Yellow
}
function Note($text) { Write-Host "      $text" -ForegroundColor DarkGray }
function Done($text, $more = @()) {
    Write-Host $Rule -ForegroundColor DarkGray
    Write-Host ''
    Write-Host "   $text" -ForegroundColor Green
    foreach ($m in $more) { Write-Host "   $m" -ForegroundColor DarkGray }
    Write-Host ''
}

# The id in a plugin folder's plugin.toml, or an empty string.
function Get-PluginId($folder) {
    $toml = Join-Path $folder 'plugin.toml'
    if (-not (Test-Path -LiteralPath $toml)) { return '' }
    $m = [regex]::Match([IO.File]::ReadAllText($toml), '(?m)^\s*id\s*=\s*"([^"]+)"')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

# Copies a folder to a place where there is none yet, and checks that every file came.
function Copy-Folder($from, $to) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $to) -Force | Out-Null
    Copy-Item -LiteralPath $from -Destination $to -Recurse -Force
    $a = @(Get-ChildItem -LiteralPath $from -Recurse -File -Force).Count
    $b = @(Get-ChildItem -LiteralPath $to -Recurse -File -Force).Count
    if ($a -ne $b) { throw "Could not copy all of $from." }
}

# The shelf made the same as a backup of it.
function Restore-Shelf($from) {
    if (Test-Path -LiteralPath $Shelf) { Remove-Item -LiteralPath $Shelf -Recurse -Force }
    Copy-Folder $from $Shelf
}

# Takes out the copies the first installer put in the plugins folder.
function Undo-FirstInstaller {
    $n = 0
    if (Test-Path -LiteralPath $Loose) {
        foreach ($d in @(Get-ChildItem -LiteralPath $Loose -Directory)) {
            if (($Ids + $OldIds) -contains (Get-PluginId $d.FullName)) {
                Copy-Folder $d.FullName (Join-Path $Backup ('plugins\' + $d.Name))
                Remove-Item -LiteralPath $d.FullName -Recurse -Force
                Good 'Removed an old copy' $d.FullName
                $n++
            }
        }
    }
}


# The oldest Pyreal these plugins run on; the one offered to who has none, and where its Windows download is.
$PyrealNeeds   = '0.5.7'
$PyrealVersion = '0.6.5'
$PyrealZip     = "pyreal-$PyrealVersion-windows-x86_64.zip"
$PyrealUrl     = "https://github.com/jacobjohnston/pyreal/releases/download/v$PyrealVersion/$PyrealZip"
$PyrealPage    = 'https://github.com/jacobjohnston/pyreal/releases'
$Remembered    = Join-Path $env:LOCALAPPDATA 'Big Brother Setup\pyreal-path.txt'

# A version as something sortable: major, minor, patch, then a release after every pre-release of it.
function Get-VersionKey($v) {
    $m = [regex]::Match([string]$v, '(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.]+))?')
    if (-not $m.Success) { return $null }
    $pre = $m.Groups[4].Value
    $n = 0
    $p = [regex]::Match($pre, '(\d+)$')
    if ($p.Success) { $n = [int]$p.Groups[1].Value }
    $rank = 1000000
    if ($pre -ne '') { $rank = $n }
    return ('{0:D4}.{1:D4}.{2:D4}.{3:D7}' -f [int]$m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value, $rank)
}

# The version of a pyreal.exe, from its folder's name (pyreal-0.5.0-preview.8), as Pyreal's download unpacks; '' when
# the folder doesn't say (Pyreal isn't started just to ask it).
function Get-PyrealVersion($exe) {
    $dir = Split-Path -Leaf (Split-Path -Parent $exe)
    $m = [regex]::Match($dir, '\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?')
    if ($m.Success) { return $m.Value }
    # (Pyreal 0.6.6 on unpacks as just "Pyreal", and updates itself in place: the version is the program's own.)
    try {
        $m = [regex]::Match([string](Get-Item -LiteralPath $exe).VersionInfo.ProductVersion, '\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?')
        if ($m.Success) { return $m.Value }
    } catch { }
    return ''
}

# Every pyreal.exe in the usual places, newest first: { Exe, Version }.
function Find-Pyreal {
    $places = @()
    if (Test-Path -LiteralPath $Remembered) { $places += Split-Path -Parent ([IO.File]::ReadAllText($Remembered).Trim()) }
    foreach ($p in @([Environment]::GetFolderPath('MyDocuments'), [Environment]::GetFolderPath('Desktop'),
            (Join-Path $env:USERPROFILE 'Downloads'), (Join-Path $env:LOCALAPPDATA 'Programs'),
            'C:\Games', 'C:\Pyreal')) {
        if ($p -and (Test-Path -LiteralPath $p)) { $places += $p }
    }
    $found = @{}
    foreach ($p in $places) {
        foreach ($f in @(Get-ChildItem -LiteralPath $p -Filter 'pyreal.exe' -Recurse -Depth 3 -File -ErrorAction SilentlyContinue)) {
            $found[$f.FullName] = $true
        }
    }
    $list = @()
    foreach ($exe in $found.Keys) {
        $v = Get-PyrealVersion $exe
        $list += [pscustomobject]@{ Exe = $exe; Version = $v; Key = (Get-VersionKey $v) }
    }
    return @($list | Sort-Object Key -Descending)
}

# Downloads and unpacks the Pyreal these plugins were made for; answers its pyreal.exe, or '' and says why.
function Install-Pyreal {
    $where = Read-Host "   Where should Pyreal go? Press Enter for $([Environment]::GetFolderPath('MyDocuments'))"
    if ($where -eq '') { $where = [Environment]::GetFolderPath('MyDocuments') }
    New-Item -ItemType Directory -Path $where -Force | Out-Null
    $zip = Join-Path $env:TEMP $PyrealZip
    try {
        Note "Downloading Pyreal $PyrealVersion from GitHub (this can take a few minutes)..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $PyrealUrl -OutFile $zip -UseBasicParsing
        if ((Get-Item -LiteralPath $zip).Length -lt 5MB) { throw 'the download is too small to be Pyreal' }
        # Checked against the release's own list of checksums.
        $sums = Join-Path $env:TEMP 'pyreal-SHA256SUMS.txt'
        Invoke-WebRequest -Uri ($PyrealUrl -replace '[^/]+$', 'SHA256SUMS') -OutFile $sums -UseBasicParsing
        $line = @([IO.File]::ReadAllLines($sums) | Where-Object { $_ -like "*$PyrealZip*" }) | Select-Object -First 1
        if (-not $line) { throw 'the release lists no checksum for its Windows download' }
        $want = ($line -split '\s+')[0].ToLower()
        $got = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
        if ($want -ne $got) { throw 'the download does not match the release''s checksum (it may be damaged); try again' }
        Good 'Download checked'
        Note 'Unpacking...'
        # Unpacked aside first, so it lands as one pyreal-<version> folder whatever the zip holds at its top.
        $tmp = Join-Path $env:TEMP ('bb-pyreal-' + [guid]::NewGuid().ToString('N'))
        Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
        $top = @(Get-ChildItem -LiteralPath $tmp -Force)
        $dest = Join-Path $where "pyreal-$PyrealVersion"
        if (Test-Path -LiteralPath $dest) { throw "$dest is there already: rename or remove it, then run this setup again" }
        # (Copied, not moved: the temp folder may be on another drive than where Pyreal goes.)
        $from = $tmp
        if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $from = $top[0].FullName }
        Copy-Folder $from $dest
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
    } catch {
        Warn ("Could not download Pyreal: " + $_.Exception.Message)
        Warn "Download $PyrealZip yourself from $PyrealPage, right-click it, Extract All, then run this setup again."
        $open = Read-Host '   Open that page now? (Y/N)'
        if ($open -match '^[Yy]') { Start-Process $PyrealPage }
        return ''
    }
    $exe = @(Get-ChildItem -LiteralPath (Join-Path $where "pyreal-$PyrealVersion") -Filter 'pyreal.exe' -Recurse -Depth 3 -File -ErrorAction SilentlyContinue |
        Select-Object -First 1)
    if ($exe.Count -eq 0) { Warn 'Pyreal was unpacked, but its pyreal.exe was not found.'; return '' }
    $exe = $exe[0].FullName
    New-Item -ItemType Directory -Path (Split-Path -Parent $Remembered) -Force | Out-Null
    [IO.File]::WriteAllText($Remembered, $exe, $Utf8)
    try {
        $sh = New-Object -ComObject WScript.Shell
        $lnk = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) "Pyreal $PyrealVersion.lnk"))
        $lnk.TargetPath = $exe
        $lnk.WorkingDirectory = Split-Path -Parent $exe
        $lnk.Save()
        Good "Pyreal $PyrealVersion installed, with a shortcut on your desktop" (Split-Path -Parent $exe)
    } catch {
        Good "Pyreal $PyrealVersion installed" (Split-Path -Parent $exe)
    }
    return $exe
}

# Whether there is a Pyreal new enough; if not, offers to get it. Never stops the plugins' install.
function Check-Pyreal {
    $need = Get-VersionKey $PyrealNeeds
    $all = Find-Pyreal
    $best = $all | Select-Object -First 1
    if ($best -and $best.Key -and $best.Key -ge $need) {
        Good "Pyreal $($best.Version) found" (Split-Path -Parent $best.Exe)
        if ($all.Count -gt 1) {
            foreach ($o in $all) {
                if ($o.Key -and $o.Key -lt $need) { Warn "Also found Pyreal $($o.Version) at $($o.Exe): too old for Big Brother. Start the newer one." }
            }
        }
        return
    }
    if ($best -and $best.Version -eq '') {
        Warn "Found Pyreal at $($best.Exe), but its folder doesn't say which version it is. Big Brother needs $PyrealNeeds or newer."
    } elseif ($best) {
        Warn "Found Pyreal $($best.Version) at $($best.Exe), but Big Brother needs $PyrealNeeds or newer."
    } else {
        Warn 'No Pyreal found on this computer (in your Documents, Desktop, Downloads or Programs folders).'
    }
    $yes = Read-Host "   Download Pyreal $PyrealVersion now and set it up? (Y/N)"
    if ($yes -match '^[Yy]') {
        $exe = Install-Pyreal
        if ($exe -ne '') {
            Warn 'The first time Pyreal starts, it asks for your Asheron''s Call game files folder, then add your world (Conquest) to its world list.'
        }
    } else {
        Warn "Big Brother is installed anyway. Get Pyreal $PyrealNeeds or newer from $PyrealPage before you play."
    }
}

$saved = ''
$code  = 1
try {
    if (-not $Undo) {
        try { Check-Pyreal } catch { Warn ("Could not check for Pyreal (" + $_.Exception.Message + "); installing Big Brother anyway.") }
    }
    # (Pyreal makes this folder the first time it starts; the plugins can be put in place before that.)
    if (-not (Test-Path -LiteralPath $Root)) {
        if ($Undo) { throw "Pyreal's folder ($Root) is not there." }
        New-Item -ItemType Directory -Path $Root -Force | Out-Null
    }
    while (@(Get-Process -Name 'pyreal*' -ErrorAction SilentlyContinue).Count -gt 0) {
        Warn 'Pyreal is open. Close it, then press Enter here.'
        [void](Read-Host)
    }

    Undo-FirstInstaller

    if ($Undo) {
        $first = ''
        if (Test-Path -LiteralPath $Backups) {
            foreach ($b in @(Get-ChildItem -LiteralPath $Backups -Directory | Sort-Object Name)) {
                $copy = Join-Path $b.FullName 'plugin-shelf'
                if ($first -eq '' -and (Test-Path -LiteralPath $copy)) { $first = $copy }
            }
        }
        if ($first -eq '') {
            Good 'Plugin shelf was never changed'
        } else {
            if (Test-Path -LiteralPath $Shelf) {
                $saved = Join-Path $Backup 'plugin-shelf'
                Copy-Folder $Shelf $saved
            }
            Restore-Shelf $first
            Good 'Plugin shelf put back' $first
        }
        if ((Test-Path -LiteralPath $Hints) -and ([IO.File]::ReadAllText($Hints).Contains('for BigBrother'))) {
            Remove-Item -LiteralPath $Hints -Force
            Good 'Portal map removed'
        }
        Done 'All done. Pyreal is as it was before.'
        $code = 0
    } else {
        if (Test-Path -LiteralPath $Shelf) {
            $saved = Join-Path $Backup 'plugin-shelf'
            Copy-Folder $Shelf $saved
            Good 'Plugin shelf backed up' $saved
        } else {
            New-Item -ItemType Directory -Path $Shelf -Force | Out-Null
            Good 'Plugin shelf ready'
        }

        # The shelf's list, its other plugins kept as they are.
        $entries = @()
        $oldMigration = $false
        if (Test-Path -LiteralPath $Record) {
            $list = ConvertFrom-Json ([IO.File]::ReadAllText($Record))
            foreach ($e in $list) {
                if ($e -and (('' + $e.release.name) -like '*Big Brother Migration*')) { $oldMigration = $true }
                if ($e -and (($Ids + $OldIds) -notcontains $e.id)) { $entries += (ConvertTo-Json -InputObject $e -Depth 10) }
            }
        }

        foreach ($name in 'Tank', 'BigBrother') {
            $zip  = Join-Path $PSScriptRoot "$name.zip"
            $text = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "$name.json"))
            $new  = ConvertFrom-Json $text
            $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
            if ($hash -ne $new.release.sha256) { throw "$name.zip is damaged. Download the setup again." }
            $dir = Join-Path $Shelf $new.id
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Copy-Item -LiteralPath $zip -Destination (Join-Path $dir 'current.zip') -Force
            Unblock-File -LiteralPath (Join-Path $dir 'current.zip')
            $entries += $text
            Good ($new.release.name + ' ' + $new.release.version + ' installed')
        }
        [IO.File]::WriteAllText($Record, "[`n" + ($entries -join ",`n") + "`n]`n", $Utf8)

        # The portals Pyreal's travel may plan by. One that is there already is kept in the backup.
        $map = Join-Path $PSScriptRoot 'navigation-hints.tsv'
        if (Test-Path -LiteralPath $Hints) {
            New-Item -ItemType Directory -Path $Backup -Force | Out-Null
            Copy-Item -LiteralPath $Hints -Destination (Join-Path $Backup 'navigation-hints.tsv') -Force
        }
        Copy-Item -LiteralPath $map -Destination $Hints -Force
        Unblock-File -LiteralPath $Hints
        Good 'Portal map installed'

        # Tank's folders for your own loot profiles, routes and metas, made ready, with a shortcut on the desktop,
        # so there's no hunting for where they go. (Tank comes with its own; these are for yours.)
        try {
            $tankData = Join-Path $Root 'plugin-data\com.cyberchrist.tank'
            foreach ($sub in 'profiles', 'routes', 'metas') {
                New-Item -ItemType Directory -Path (Join-Path $tankData $sub) -Force | Out-Null
            }
            $note = Join-Path $tankData 'Put your files here.txt'
            if (-not (Test-Path -LiteralPath $note)) {
                [IO.File]::WriteAllText($note, "Your own files for Tank (and Big Brother) go in these folders:`r`n`r`n  profiles   loot profiles (.utl)`r`n  routes     routes (.nav)`r`n  metas      metas (.met)`r`n`r`nThen pick them in Big Brother (Loot, Nav and Hunt tabs). Tank's own come with it.`r`n", $Utf8)
            }
            $sh  = New-Object -ComObject WScript.Shell
            $lnk = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Tank Files.lnk'))
            $lnk.TargetPath = $tankData
            $lnk.Description = 'Where your own loot profiles, routes and metas for Tank go'
            $lnk.Save()
            Good 'Tank folders ready for your loot profiles, routes and metas' 'shortcut: Tank Files, on your desktop'
        } catch {
            Warn ('Tank''s folders could not be made: ' + $_.Exception.Message)
        }

        # RynthAI (Pyreal's own automation, Big Brother's hunting engine) loads loot profiles and routes from the
        # RynthSuite folder, one folder per server (made when a character first logs in). Tank's (those it comes with
        # and your own) are copied there, so Big Brother's Loot file and Route work with RynthAI too. A file already
        # there is never written over.
        try {
            $suites = @()
            if ($env:PYREAL_RYNTHSUITE_DIR) { $suites += $env:PYREAL_RYNTHSUITE_DIR }
            $suites += (Join-Path (Split-Path $Root -Parent) 'RynthSuite')
            $suites += (Join-Path $Root 'RynthSuite')
            $suite = $suites | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
            $servers = @()
            if ($suite) {
                $servers = Get-ChildItem -LiteralPath $suite -Directory | Where-Object {
                    (Test-Path -LiteralPath (Join-Path $_.FullName 'Character')) -or (Test-Path -LiteralPath (Join-Path $_.FullName 'Loot')) }
            }
            if ($servers.Count -eq 0) {
                Warn 'RynthAI''s folder isn''t made yet (it is at your first login with this Pyreal): run this setup again after logging in once, to copy your loot profiles and routes for RynthAI.'
            } else {
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $copied = 0
                foreach ($srv in $servers) {
                    foreach ($pair in @(@('profiles', 'Loot', '.utl'), @('routes', 'Nav', '.nav'))) {
                        $dest = Join-Path $srv.FullName $pair[1]
                        New-Item -ItemType Directory -Path $dest -Force | Out-Null
                        # Your own, from Tank's folder.
                        $own = Join-Path $Root ('plugin-data\com.cyberchrist.tank\' + $pair[0])
                        if (Test-Path -LiteralPath $own) {
                            foreach ($f in Get-ChildItem -LiteralPath $own -File -Filter ('*' + $pair[2])) {
                                $to = Join-Path $dest $f.Name
                                if (-not (Test-Path -LiteralPath $to)) { Copy-Item -LiteralPath $f.FullName -Destination $to; $copied++ }
                            }
                        }
                        # Those Tank comes with.
                        $zip = [IO.Compression.ZipFile]::OpenRead((Join-Path $PSScriptRoot 'Tank.zip'))
                        try {
                            foreach ($e in $zip.Entries) {
                                if ($e.FullName -like ($pair[0] + '/*' + $pair[2])) {
                                    $to = Join-Path $dest $e.Name
                                    if (-not (Test-Path -LiteralPath $to)) { [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to); $copied++ }
                                }
                            }
                        } finally { $zip.Dispose() }
                    }
                }
                Good 'Loot profiles and routes copied for RynthAI' ("$copied new, " + (($servers | ForEach-Object { $_.Name }) -join ', '))
            }
        } catch {
            Warn ('Loot profiles and routes could not be copied for RynthAI: ' + $_.Exception.Message)
        }

        # The updater: checks GitHub for a newer Big Brother and runs its setup. A shortcut on the desktop.
        try {
            $mine = Join-Path $env:LOCALAPPDATA 'Big Brother Setup'
            New-Item -ItemType Directory -Path $mine -Force | Out-Null
            $updater = Join-Path $mine 'Update Big Brother.ps1'
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Update.ps1') -Destination $updater -Force
            Unblock-File -LiteralPath $updater
            $sh  = New-Object -ComObject WScript.Shell
            $lnk = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Update Big Brother.lnk'))
            $lnk.TargetPath = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
            $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $updater + '"'
            $lnk.WorkingDirectory = $mine
            $lnk.Description = 'Checks GitHub for a newer Big Brother and installs it'
            $lnk.Save()
            Good 'Updater ready' 'shortcut: Update Big Brother, on your desktop'
        } catch {
            Warn ('The updater could not be set up: ' + $_.Exception.Message)
        }

        # Read back, as Pyreal will.
        $ids2 = @()
        $list = ConvertFrom-Json ([IO.File]::ReadAllText($Record))
        foreach ($e in $list) { $ids2 += $e.id }
        foreach ($id in $Ids) { if ($ids2 -notcontains $id) { throw "$id did not make it onto the plugin list." } }

        if (Test-Path -LiteralPath $Loose) {
            foreach ($d in @(Get-ChildItem -LiteralPath $Loose -Directory)) {
                $toml = Join-Path $d.FullName 'plugin.toml'
                if ((Test-Path -LiteralPath $toml) -and ([IO.File]::ReadAllText($toml) -match '(?m)^\s*name\s*=\s*"Big Brother Migration"')) { $oldMigration = $true }
            }
        }
        $more = @('If Tank or Big Brother isn''t ticked on Pyreal''s Plugins screen, tick it.')
        if ($oldMigration) { $more += 'Big Brother Migration is no longer used: you can remove it from that screen.' }
        Done 'All done. Start Pyreal and log in; Big Brother opens on its own.' $more
        $code = 0
    }
} catch {
    Write-Host ''
    Write-Host ('   ' + [char]0x00D7 + '  Stopped: ' + $_.Exception.Message) -ForegroundColor Red
    if ($saved -ne '' -and (Test-Path -LiteralPath $saved)) {
        try { Restore-Shelf $saved; Good 'The plugin shelf was put back as it was.' }
        catch { Warn "The plugin shelf could not be put back. A copy of it is in $saved" }
    }
}
exit $code
