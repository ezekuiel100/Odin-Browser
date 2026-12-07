param([string]$Browser = ".\browser.exe")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "_local/reports/interaction"
New-Item -ItemType Directory -Force $out | Out-Null
$checks = 0
$fails = 0
function Check-Pixel($bmp, $x, $y, $green, $name) {
    $pixel = $bmp.GetPixel($x,$y)
    $ok = if ($green) { $pixel.R -eq 0 -and $pixel.G -eq 255 -and $pixel.B -eq 0 } else { $pixel.R -eq 255 -and $pixel.G -eq 0 -and $pixel.B -eq 0 }
    $script:checks++
    if ($ok) { Write-Host "PASS $name" } else { $script:fails++; Write-Host "FAIL $name ($pixel)" }
}
function Render($fixture, $name, $mx=-1, $my=-1, $frames=1, $click=0) {
    $png=Join-Path $out "$name.png"
    & $Browser --render (Join-Path $root "tests/paint/$fixture.html") $png 400 180 $mx $my $frames 0 0 $click
    if ($LASTEXITCODE -ne 0) { throw "Render failed: $name" }
    return [System.Drawing.Bitmap]::FromFile($png)
}
$bmp=Render "interaction-live" "idle"
try { Check-Pixel $bmp 60 40 $false "idle pointer does not hover" } finally { $bmp.Dispose() }
$bmp=Render "interaction-live" "hover-single-frame" 60 40
try { Check-Pixel $bmp 60 40 $true "ancestor hover settles in a single-frame capture" } finally { $bmp.Dispose() }
$bmp=Render "interaction-live" "hover-queries" 60 40 4
try { Check-Pixel $bmp 310 25 $true "JS queries observe pointer hover and relational selectors" } finally { $bmp.Dispose() }
$bmp=Render "interaction-live" "click-focus" 60 40 4 1
try {
    Check-Pixel $bmp 310 55 $true "focus event observes active pointer, CSSOM and focus-within"
    Check-Pixel $bmp 310 85 $true "click handler observes hover, active and focus"
    Check-Pixel $bmp 310 115 $true "pointer release clears active state"
} finally { $bmp.Dispose() }
$bmp=Render "interaction-script-focus" "script-focus" -1 -1 2
try {
    Check-Pixel $bmp 310 25 $true "script focus synchronously updates queries, style and geometry"
    Check-Pixel $bmp 310 55 $true "second focus updates focus-visible and relational selectors"
    Check-Pixel $bmp 310 85 $true "focus events preserve capture, bubbling and order"
    Check-Pixel $bmp 310 115 $true "blur synchronously restores styles"
} finally { $bmp.Dispose() }
Write-Host "$checks checks, $fails failures"
if ($fails -gt 0) { exit 1 }
