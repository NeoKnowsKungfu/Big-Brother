# Checks GitHub for a newer Big Brother and, if there is one, downloads its setup and runs it.
# Installed by Big Brother's setup, with a desktop shortcut "Update Big Brother".
$ErrorActionPreference = 'Stop'
$Repo   = 'NeoKnowsKungfu/Big-Brother'
$Record = Join-Path $env:APPDATA 'Pyreal\plugin-shelf\installed.json'

function Good($text) { Write-Host "   $text" -ForegroundColor Green }
function Warn($text) { Write-Host "   $text" -ForegroundColor Yellow }

# "2.3.6" from "v2.3.6" or "2.3.6+bb69"; $null when it isn't a version.
function As-Version($text) {
    $m = [regex]::Match([string]$text, '(\d+)\.(\d+)\.(\d+)')
    if (-not $m.Success) { return $null }
    return [version]($m.Groups[1].Value + '.' + $m.Groups[2].Value + '.' + $m.Groups[3].Value)
}

$code = 1
try {
    Write-Host 'Big Brother: checking for a newer version' -ForegroundColor Cyan
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $have = $null
    if (Test-Path -LiteralPath $Record) {
        foreach ($e in (ConvertFrom-Json ([IO.File]::ReadAllText($Record)))) {
            if ($e.id -eq 'com.cyberchrist.bigbrother') { $have = As-Version $e.release.version }
        }
    }
    if ($have) { Good "Installed: Big Brother $have" } else { Warn 'Big Brother is not installed yet' }

    # The newest published release, pre-releases included (GitHub's "latest" leaves those out).
    $all = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases?per_page=30" `
        -Headers @{ 'User-Agent' = 'BigBrotherUpdater'; 'Accept' = 'application/vnd.github+json' }
    $latest = $null
    foreach ($r in @($all)) {
        if (-not $r.draft -and (As-Version $r.tag_name)) {
            if (-not $latest -or (As-Version $r.tag_name) -gt (As-Version $latest.tag_name)) { $latest = $r }
        }
    }
    if (-not $latest) { throw 'there is no release on GitHub yet' }
    $newest = As-Version $latest.tag_name
    if (-not $newest) { throw "the newest release on GitHub ($($latest.tag_name)) has no version number" }
    Good "Newest on GitHub: Big Brother $newest ($($latest.name))"

    if ($have -and $have -ge $newest) {
        Write-Host ''
        Write-Host 'You have the newest Big Brother. Nothing to do.' -ForegroundColor Green
        $code = 0
    } else {
        $asset = $latest.assets | Where-Object { $_.name -match '^Big.Brother.Setup.*\.exe$' } | Select-Object -First 1
        if (-not $asset) { throw 'the newest release has no Big Brother Setup .exe attached' }
        $file = Join-Path $env:TEMP $asset.name
        Write-Host "   Downloading $($asset.name) ($([math]::Round($asset.size / 1MB, 1)) MB)"
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $file -UseBasicParsing `
            -Headers @{ 'User-Agent' = 'BigBrotherUpdater' }
        if ((Get-Item -LiteralPath $file).Length -ne $asset.size) { throw 'the download is incomplete; try again' }
        # GitHub gives each file's SHA-256 ("sha256:..."): the download must match it.
        if ($asset.digest -and ([string]$asset.digest).StartsWith('sha256:')) {
            $want = ([string]$asset.digest).Substring(7).ToLower()
            $got  = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLower()
            if ($got -ne $want) { Remove-Item -LiteralPath $file -Force; throw 'the download does not match GitHub''s checksum; try again' }
            Good 'Checked against GitHub''s checksum'
        }
        Unblock-File -LiteralPath $file
        Write-Host ''
        Write-Host 'Starting the setup. Close Pyreal, then press I in it to install.' -ForegroundColor Green
        Start-Process -FilePath $file
        $code = 0
    }
} catch {
    Write-Host ''
    Write-Host ('Could not update: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host "   You can download the newest setup yourself: https://github.com/$Repo/releases"
}
Write-Host ''
Write-Host 'Press Enter to close.'
[void](Read-Host)
exit $code
