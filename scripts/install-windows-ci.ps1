param(
  [Parameter(Mandatory)]
  [ValidateSet('1.0.0-rc1+3c0520448', '1.0.0-rc2+ca74ebe6d')]
  [string]$Version,
  [string]$ArchiveDirectory
)

# The hosted Windows image no longer guarantees a Unix unzip command on PATH.
# Use an isolated tools directory, with no changes to the user's default SDK.
$ErrorActionPreference = 'Stop'
$hashes = @{
  '1.0.0-rc1+3c0520448' = @{
    tools = '6f2d0b32a2327decbcee14b39bd037c831ab055b6faf5bb9d1afe5db28fda0ab'
    core  = '77e1b9c73a9aba7bfa7a5c06687ba7ab2335305c8328e168bdc25d9f6237a08c'
  }
  '1.0.0-rc2+ca74ebe6d' = @{
    tools = '013bff21cc02fe9e88136a7fdc0411bdbe5955e40f6a0cb093643fd3d3d849ae'
    core  = 'bec6d79ccd6a3c70992c0de346d52f9eb85f068e7ffacc0de62db36bd28fcecf'
  }
}
$build = [Uri]::EscapeDataString($Version)
$urls = @{
  tools = "https://cli.moonbitlang.com/binaries/$build/moonbit-windows-x86_64.zip"
  core = "https://cli.moonbitlang.com/cores/core-$build.zip"
}
$work = Join-Path $env:RUNNER_TEMP ("moonshacl-" + [guid]::NewGuid().ToString('N'))
$sdk = Join-Path $work 'moon'
New-Item -ItemType Directory -Path $sdk | Out-Null
foreach ($key in 'tools','core') {
  if ($ArchiveDirectory) {
    $archive = (Resolve-Path -LiteralPath (Join-Path $ArchiveDirectory "$key.zip")).Path
  } else {
    $archive = Join-Path $work "$key.zip"
    Invoke-WebRequest -Uri $urls[$key] -OutFile $archive -MaximumRetryCount 3 -RetryIntervalSec 3
  }
  if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash -ne $hashes[$Version][$key]) {
    throw "SHA-256 mismatch for $key ($Version)"
  }
  $target = if ($key -eq 'core') { Join-Path $sdk 'lib' } else { $sdk }
  [System.IO.Compression.ZipFile]::ExtractToDirectory($archive, $target)
}
$env:MOON_HOME = $sdk
$env:PATH = "$sdk\bin;$env:PATH"
moon version --all
if ($LASTEXITCODE) { throw 'MoonBit version check failed' }
moon -C "$sdk\lib\core" bundle --warn-list -a --all
if ($LASTEXITCODE) { throw 'Failed to build Core' }
"MOON_HOME=$sdk" | Add-Content -LiteralPath $env:GITHUB_ENV -Encoding utf8
"$sdk\bin" | Add-Content -LiteralPath $env:GITHUB_PATH -Encoding utf8
