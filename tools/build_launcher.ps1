[CmdletBinding()]
param(
    [string]$Destination,
    [switch]$Preview
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$scratch = Join-Path $root 'work\phase2\launcher'
New-Item -Path $scratch -ItemType Directory -Force | Out-Null
if (-not $Destination) {
    if (-not $Preview) { throw 'Provide -Destination pointing to a build folder, or specify -Preview.' }
    $Destination = $scratch
}
$outdir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$baseline = [IO.Path]::GetFullPath((Join-Path $root 'Game')).TrimEnd('\')
if ($outdir.TrimEnd('\') -eq $baseline -or $outdir.StartsWith($baseline+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Refusing to modify the baseline Game folder.'
}
if (-not $Preview -and -not (Test-Path -LiteralPath (Join-Path $outdir 'Game.exe') -PathType Leaf)) {
    throw 'Game.exe is missing at the destination.'
}
New-Item -ItemType Directory -Path $outdir -Force | Out-Null
$compiler = Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
$title = Join-Path $root 'Game\Graphics\Titles\1title.jpg'
$source = Join-Path $root 'src\Launcher.cs'
$exe = Join-Path $outdir 'Rainblood.exe'
$ico = Join-Path $scratch 'original.ico'
Add-Type -AssemblyName System.Drawing
$gameIcon = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $root 'Game\Game.exe'))
$stream = [IO.File]::Create($ico)
try { $gameIcon.Save($stream) } finally { $stream.Dispose(); $gameIcon.Dispose() }
& $compiler /nologo /target:winexe /optimize+ /codepage:65001 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll "/resource:$title,Title.jpg" "/win32icon:$ico" "/out:$exe" $source
if ($LASTEXITCODE -ne 0) { throw "Launcher compile error $LASTEXITCODE" }
Write-Output $exe
if ($Preview) {
    $png = Join-Path $scratch 'launcher.png'
    $process = Start-Process -FilePath $exe -ArgumentList ('--preview "' + $png + '"') -WorkingDirectory $outdir -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Preview failed. See $png.log" }
    Write-Output $png
}
