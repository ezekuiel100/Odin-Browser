param([string]$Browser = ".\browser.exe")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$exe = if ([IO.Path]::IsPathRooted($Browser)) { $Browser } else { Join-Path $root $Browser }
$out = Join-Path $root "_local\reports\cssom-registered"
New-Item -ItemType Directory -Force $out | Out-Null
$png = Join-Path $out "cssom-registered.png"
& $exe --render (Join-Path $root "tests\paint\cssom-registered.html") $png 240 250 0 0 3 | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Render failed" }
$bmp = [Drawing.Bitmap]::new($png)
try {
    function Check-Pixel([string]$name,[int]$x,[int]$y,[int]$r,[int]$g,[int]$b) {
        $p=$bmp.GetPixel($x,$y)
        if ([Math]::Abs($p.R-$r) -gt 3 -or [Math]::Abs($p.G-$g) -gt 3 -or [Math]::Abs($p.B-$b) -gt 3) {
            throw "$name at ($x,$y): got $($p.R),$($p.G),$($p.B); expected $r,$g,$b"
        }
        Write-Output "PASS $name"
    }
    Check-Pixel "registered translation and opacity midpoint" 70 20 127 229 127
    Check-Pixel "original animated position is empty" 20 20 255 255 255
    Check-Pixel "registered color midpoint in OKLab" 20 80 99 99 99
    Check-Pixel "important consumer excludes animation" 20 140 0 204 0
    Check-Pixel "dynamic registration fallback" 20 200 0 204 0
    Check-Pixel "dynamic translation leaves old edge empty" 12 200 255 255 255
    Check-Pixel "CSSOM pending and inverse serializers" 160 20 0 128 0
    Check-Pixel "registration rejects duplicate" 160 50 0 128 0
    Write-Output "cssom-registered: 8 PASS / 0 FAIL"
} finally { $bmp.Dispose() }
