param([string]$Browser = ".\browser.exe")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "_local/reports/color-typography"
New-Item -ItemType Directory -Force $out | Out-Null
$png = Join-Path $out "color-typography.png"
$template = [IO.File]::ReadAllText((Join-Path $root "tests/paint/color-typography.html"))
$roboto = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $root "vendor/imgui/imgui/misc/fonts/Roboto-Medium.ttf")))
$variable = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $root "src/varfont/testdata/worksans-var-latin.woff2")))
$template = $template.Replace('../../vendor/imgui/imgui/misc/fonts/Roboto-Medium.ttf', ('data:font/ttf;base64,'+$roboto))
$template = $template.Replace('../../src/varfont/testdata/worksans-var-latin.woff2', ('data:font/woff2;base64,'+$variable))
$inputPath = Join-Path $out "color-typography.html"
[IO.File]::WriteAllText($inputPath, $template)
$info = New-Object System.Diagnostics.ProcessStartInfo
$info.FileName = (Resolve-Path $Browser).Path
$info.Arguments = '--render "' + $inputPath + '" "' + $png + '" 400 300 -1 -1 30'
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$process = New-Object System.Diagnostics.Process
$process.StartInfo = $info
try {
    [void]$process.Start()
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit(30000)) {
        $process.Kill()
        $process.WaitForExit()
        throw "Render exceeded 30 seconds"
    }
    if ($process.ExitCode -ne 0) { throw ("Render failed: " + $stderr.Result) }
    if ($stdout.Result) { Write-Host $stdout.Result.Trim() }
    if ($stderr.Result) { Write-Host $stderr.Result.Trim() }
} finally { $process.Dispose() }
$bmp = [System.Drawing.Bitmap]::FromFile($png)
$fails = 0
try {
    $cases = @(
        @(40,20,128,128,128,"sRGB midpoint"),
        @(120,20,188,188,188,"linear midpoint"),
        @(200,20,99,99,99,"OKLab midpoint"),
        @(280,20,0,255,0,"longer hue path"),
        @(360,60,0,255,0,"computed font settings"),
        @(360,90,0,255,0,"conditional hyphen wrapping"),
        @(360,120,0,255,0,"OpenType ligature width"),
        @(360,150,0,255,0,"explicit axis matches font-weight")
    )
    foreach ($c in $cases) {
        $p = $bmp.GetPixel($c[0],$c[1])
        $ok = [Math]::Abs($p.R-$c[2]) -le 1 -and [Math]::Abs($p.G-$c[3]) -le 1 -and [Math]::Abs($p.B-$c[4]) -le 1
        if ($ok) { Write-Host "PASS $($c[5])" } else { $fails++; Write-Host "FAIL $($c[5]) ($p)" }
    }
    # Both feature paths must actually draw glyph ink, not only report widths.
    foreach ($row in @(50,90)) {
        $ink = 0
        for ($y=$row; $y -lt $row+32; $y++) {
            for ($x=10; $x -lt 120; $x++) {
                $p=$bmp.GetPixel($x,$y)
                if ($p.R -lt 150 -and $p.G -lt 150 -and $p.B -lt 150) { $ink++ }
            }
        }
        if ($ink -gt 50) { Write-Host "PASS glyph ink at row $row" } else { $fails++; Write-Host "FAIL missing glyph ink at row $row" }
    }
} finally { $bmp.Dispose() }
Write-Host "10 checks, $fails failures"
if ($fails -gt 0) { exit 1 }
exit 0
