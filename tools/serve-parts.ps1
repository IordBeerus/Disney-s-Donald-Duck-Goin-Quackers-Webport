# Serve a disc folder (manifest.json + parts) to the site, without putting the game in the repo.
#
#   powershell -ExecutionPolicy Bypass -File tools\serve-parts.ps1 -Dir C:\my-disc\disc
#
# It prints the address to open, for example:
#   https://<your-name>.github.io/Disney-s-Donald-Duck-Goin-Quackers-Webport/?disc=http://localhost:8788/
# Keep this window open while you play. Close it to stop.

param(
  [string]$Dir = 'disc',
  [int]$Port = 8788
)

$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Dir).ProviderPath.TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $Root 'manifest.json'))) {
  throw "No manifest.json in $Root. Make one first with tools\split-disc.ps1 -Out `"$Root`"."
}

$listener = $null; $chosen = 0; $last = $Port + 20
foreach ($try in $Port..$last) {
  $l = New-Object System.Net.HttpListener
  $l.Prefixes.Add("http://localhost:$try/")
  try { $l.Start(); $listener = $l; $chosen = $try; break } catch { $l.Close() }
}
if (-not $listener) { throw "Could not open a local port ($Port-$last are all busy)." }

$mime = @{ '.json' = 'application/json'; '.bin' = 'application/octet-stream' }
$sep = [IO.Path]::DirectorySeparatorChar

Write-Host ''
Write-Host "Disc parts are served from $Root"
Write-Host "Open the site with this added to its address:"
Write-Host "    ?disc=http://localhost:$chosen/"
Write-Host ''
Write-Host 'Keep this window open while you play. Close it to stop.'

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $req = $ctx.Request; $res = $ctx.Response
  try {
    # the page is on another address, so the parts need cross-origin permission
    $res.AddHeader('Access-Control-Allow-Origin', '*')
    $res.AddHeader('Access-Control-Allow-Private-Network', 'true')   # Chrome asks before a public page reads localhost
    $res.AddHeader('Access-Control-Allow-Headers', '*')
    $res.AddHeader('Access-Control-Expose-Headers', '*')
    $res.AddHeader('Cross-Origin-Resource-Policy', 'cross-origin')
    $res.AddHeader('Cache-Control', 'no-store')

    if ($req.HttpMethod -eq 'OPTIONS') { $res.StatusCode = 204; return }

    $rel = [Uri]::UnescapeDataString($req.Url.AbsolutePath).TrimStart('/')
    $full = [IO.Path]::GetFullPath((Join-Path $Root ($rel -replace '/', '\')))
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
