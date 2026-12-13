# Split a disc image (or the zip that holds it) into parts the site can download and join.
#
#   powershell -ExecutionPolicy Bypass -File tools/split-disc.ps1 -Path "C:\path\to\game.zip"
#
# Writes disc\manifest.json and disc\part-000.bin, part-001.bin, ...  Commit the disc folder and push.
# GitHub refuses single files over 100 MB, so the default part is 90 MiB; the whole set must stay
# under the 1 GB site limit of GitHub Pages.

param(
  [Parameter(Mandatory = $true)][string]$Path,
  [int]$PartMiB = 90,
  [string]$Out = 'disc'
)

$ErrorActionPreference = 'Stop'
$Exts = @('.iso', '.gcm', '.rvz', '.gcz', '.ciso', '.wia')
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Path = (Resolve-Path -LiteralPath $Path).ProviderPath
if ($PartMiB -lt 1 -or $PartMiB -gt 95) { throw 'PartMiB must be between 1 and 95 (GitHub refuses 100 MB and more).' }
$OutDir = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path (Get-Location).ProviderPath $Out }

# ---------- find the disc inside the zip, or take the file as it is ----------
$src = $null; $zip = $null; $discName = $null
$ext = [IO.Path]::GetExtension($Path).ToLower()
if ($ext -eq '.zip') {
  $zip = [IO.Compression.ZipFile]::OpenRead($Path)
  $entry = $zip.Entries |
    Where-Object { $Exts -contains [IO.Path]::GetExtension($_.Name).ToLower() } |
    Sort-Object Length -Descending | Select-Object -First 1
  if (-not $entry) { $zip.Dispose(); throw "There is no GameCube disc image (.iso, .rvz, .gcm...) inside $Path" }
  $discName = 'goin-quackers' + [IO.Path]::GetExtension($entry.Name).ToLower()
  $src = $entry.Open()
  $srcSize = $entry.Length
} elseif ($Exts -contains $ext) {
  $discName = 'goin-quackers' + $ext
  $src = [IO.File]::OpenRead($Path)
  $srcSize = $src.Length
} else {
  throw "Choose the game zip or a disc image (.iso, .rvz, .gcm...), not $ext"
}

# ---------- copy the disc out in parts ----------
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Get-ChildItem -LiteralPath $OutDir -Filter 'part-*.bin' | Remove-Item -Force

$limit = [long]$PartMiB * 1MB
$buf = New-Object byte[] (1MB)
$parts = @(); $total = 0L; $i = 0
try {
  while ($true) {
    $name = 'part-{0:D3}.bin' -f $i
    $full = Join-Path $OutDir $name
    $fs = [IO.File]::Create($full)
    $written = 0L
    try {
      while ($written -lt $limit) {
        $n = $src.Read($buf, 0, $buf.Length)
        if ($n -le 0) { break }
        $fs.Write($buf, 0, $n)
        $written += $n
      }
    } finally { $fs.Dispose() }
    if ($written -eq 0) { Remove-Item -LiteralPath $full -Force; break }
    $parts += $name; $total += $written; $i++
    Write-Host ("  {0}  {1,8:N1} MB" -f $name, ($written / 1MB))
    if ($written -lt $limit) { break }
  }
} finally {
  if ($src) { $src.Dispose() }
  if ($zip) { $zip.Dispose() }
}

if (-not $parts.Count) { throw 'Nothing was written: the disc image is empty.' }

# ---------- the list the page reads ----------
$manifest = [ordered]@{ file = $discName; size = $total; partMiB = $PartMiB; parts = $parts }
$json = $manifest | ConvertTo-Json
Set-Content -LiteralPath (Join-Path $OutDir 'manifest.json') -Value $json -Encoding ASCII

Write-Host ''
Write-Host ("Done: {0} part(s), {1:N1} MB together, in {2}" -f $parts.Count, ($total / 1MB), $OutDir)
if ($srcSize -and $srcSize -ne $total) { Write-Host ("Warning: the disc is {0:N1} MB but {1:N1} MB was written." -f ($srcSize / 1MB), ($total / 1MB)) }
Write-Host 'Next: commit and push the disc folder, then open the site.'
