# Donald Duck: Goin' Quackers - one-game player built on gamecube-webgpu (Dolphin in the browser).
# The game is stored inside this folder, in .\game\  -  no zip or other file is needed to play.
# 1) Serves this folder on http://localhost with the headers the emulator needs.
# 2) Opens the game in a tab of your default web browser. Close this window to stop the player.
# (Only if .\game\ is ever deleted does it ask you once for the game file again.)

$ErrorActionPreference = 'Stop'
$Root    = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\')
$GameDir = Join-Path $Root 'game'
$Json    = Join-Path $GameDir 'game.json'
$Exts    = @('.iso', '.gcm', '.rvz', '.gcz', '.ciso', '.wia')

$Host.UI.RawUI.WindowTitle = "Goin' Quackers player"

# ---------- the stored game ----------
$ready = $false
if (Test-Path -LiteralPath $Json) {
  $info = Get-Content -LiteralPath $Json -Raw | ConvertFrom-Json
  $ready = Test-Path -LiteralPath (Join-Path $GameDir $info.file)
}
if (-not $ready) {
  # the stored game is missing (the game folder was deleted): ask for the game once, then keep a copy here
  Add-Type -AssemblyName System.Windows.Forms
  $dlg = New-Object System.Windows.Forms.OpenFileDialog
  $dlg.Title = "The game file is missing. Where is Goin' Quackers? (zip or disc image)"
  $dlg.Filter = 'Zip or disc image|*.zip;*.iso;*.gcm;*.rvz;*.gcz;*.ciso;*.wia'
  if ($dlg.ShowDialog() -ne 'OK') { Write-Host 'No game chosen.'; exit 1 }
  $Zip = $dlg.FileName
  New-Item -ItemType Directory -Force -Path $GameDir | Out-Null
  $ext = [IO.Path]::GetExtension($Zip).ToLower()
  if ($Exts -contains $ext) {
    # a bare disc image: copy it in
    $name = "goin-quackers$ext"
    Write-Host "Copying the disc image (one time only)..."
    Copy-Item -LiteralPath $Zip -Destination (Join-Path $GameDir $name) -Force
  } else {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($Zip)
    try {
      $entry = $z.Entries | Where-Object { $Exts -contains [IO.Path]::GetExtension($_.Name).ToLower() } |
               Sort-Object Length -Descending | Select-Object -First 1
      if (-not $entry) { throw "There is no GameCube disc image (.iso, .rvz, .gcm...) inside $Zip" }
      $name = 'goin-quackers' + [IO.Path]::GetExtension($entry.Name).ToLower()
      Write-Host ("Extracting {0} ({1:N0} MB) - one time only, this can take a minute..." -f $entry.Name, ($entry.Length / 1MB))
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $GameDir $name), $true)
    } finally { $z.Dispose() }
  }
  Set-Content -LiteralPath $Json -Value ('{"file":"' + $name + '"}') -Encoding ASCII
  Write-Host 'Disc ready.'
}

# ---------- 1. local web server ----------
$listener = $null; $port = 0
foreach ($p in 8772..8799) {
  $l = New-Object System.Net.HttpListener
  $l.Prefixes.Add("http://localhost:$p/")
  try { $l.Start(); $listener = $l; $port = $p; break } catch { $l.Close() }
}
if (-not $listener) { throw 'Could not open a local port (8772-8799 are all busy).' }

$mime = @{
  '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript'; '.mjs' = 'text/javascript'
  '.wasm' = 'application/wasm'; '.json' = 'application/json'; '.css' = 'text/css'
  '.jpg' = 'image/jpeg'; '.png' = 'image/png'; '.webp' = 'image/webp'; '.svg' = 'image/svg+xml'
  '.glb' = 'model/gltf-binary'; '.txt' = 'text/plain; charset=utf-8'
}

$url = "http://localhost:$port/"
Write-Host ''
Write-Host "Goin' Quackers is running at $url"
Write-Host 'Keep this window open while you play. Close it to stop.'

# ---------- 2. open the game as a normal tab in your default web browser ----------
Start-Process $url

$sep = [IO.Path]::DirectorySeparatorChar
while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request; $res = $ctx.Response
  try {
    $path = [Uri]::UnescapeDataString($req.Url.AbsolutePath)
    if ($path -eq '/') { $path = '/index.html' }
    $full = [IO.Path]::GetFullPath((Join-Path $Root ($path.TrimStart('/') -replace '/', '\')))
    $res.AddHeader('Cross-Origin-Opener-Policy', 'same-origin')
    $res.AddHeader('Cross-Origin-Embedder-Policy', 'require-corp')
    $res.AddHeader('Cross-Origin-Resource-Policy', 'same-origin')
    $res.AddHeader('Cache-Control', 'no-store')
    if (-not $full.StartsWith($Root + $sep, [StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-Path -LiteralPath $full -PathType Leaf) -or
        ($req.HttpMethod -ne 'GET' -and $req.HttpMethod -ne 'HEAD')) {
      $res.StatusCode = 404
    } else {
      $type = $mime[[IO.Path]::GetExtension($full).ToLower()]
      $res.ContentType = $(if ($type) { $type } else { 'application/octet-stream' })
      $fs = [IO.File]::OpenRead($full)
      try {
        $res.ContentLength64 = $fs.Length
        if ($req.HttpMethod -eq 'GET') { $fs.CopyTo($res.OutputStream, 1MB) }
      } finally { $fs.Dispose() }
    }
  } catch {
    # the browser closed the connection early; carry on
  } finally {
    try { $res.Close() } catch { }
  }
}
