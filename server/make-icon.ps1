<#
  Draws Gnauralcity's AppCore.ico: white headphones with an amber sine wave between the ear cups,
  on a teal rounded square (teal keeps Gnauralcity apart from MindWave's purple icon).

    pwsh -File make-icon.ps1 [-OutFile <path.ico>] [-PreviewDir <folder>]

  Every size of the icon is drawn on its own (not downscaled from 256), so the 16-24 px frames get
  thicker strokes. The ICO stores PNG frames, like the other hosts' AppCore.ico.
  -PreviewDir also writes each frame as a PNG plus preview.png (256/64/32/16, light and dark band).

  After changing the icon, stamp it into the launcher (AppMain.exe has no icon of its own):
    <AppCore bin>\IconStamp.exe AppMain.exe AppCore.ico
  or re-run HostKitCore\scripts\sync-appcore-launcher.ps1 without -MissingOnly.
#>
param(
  [string]$OutFile = (Join-Path $PSScriptRoot 'AppCore.ico'),
  [string]$PreviewDir
)
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'

function New-RoundRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = 2 * $r
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

# One period of a sine from x0 to x1 around cy, in design units scaled by $s.
function Get-SinePoints([single]$s, [single]$x0, [single]$x1, [single]$cy, [single]$amp) {
  $n = 200
  $pts = New-Object 'System.Drawing.PointF[]' ($n + 1)
  for ($i = 0; $i -le $n; $i++) {
    $t = $i / $n
    $px = [single](($x0 + ($x1 - $x0) * $t) * $s)
    $py = [single](($cy - $amp * [Math]::Sin(2 * [Math]::PI * $t)) * $s)
    $pts[$i] = [System.Drawing.PointF]::new($px, $py)
  }
  return , $pts
}

function New-RoundPen([System.Drawing.Color]$c, [single]$w) {
  $pen = New-Object System.Drawing.Pen($c, $w)
  $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
  return $pen
}

# All geometry is in a 256-unit design space, scaled by $s = size/256.
function Render([int]$size) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.Clear([System.Drawing.Color]::Transparent)
  $s = $size / 256.0

  $m = 8 * $s
  $bg = New-RoundRect $m $m ($size - 2 * $m) ($size - 2 * $m) (52 * $s)
  $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.PointF(0, 0)), (New-Object System.Drawing.PointF(0, $size)),
    [System.Drawing.Color]::FromArgb(255, 0x1F, 0xBF, 0xA5), [System.Drawing.Color]::FromArgb(255, 0x0B, 0x6E, 0x63))
  $g.FillPath($grad, $bg)

  $white = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
  $amber = [System.Drawing.Color]::FromArgb(255, 0xFF, 0xC8, 0x57)
  $w = if ($size -le 24) { 24 } else { 18 }

  $g.DrawArc((New-RoundPen $white ($w * $s)), 52 * $s, 46 * $s, 152 * $s, 152 * $s, 180, 180)
  $cup = New-Object System.Drawing.SolidBrush($white)
  $g.FillPath($cup, (New-RoundRect (40 * $s) (116 * $s) (40 * $s) (82 * $s) (16 * $s)))
  $g.FillPath($cup, (New-RoundRect (176 * $s) (116 * $s) (40 * $s) (82 * $s) (16 * $s)))
  $g.DrawLines((New-RoundPen $amber (($w - 4) * $s)), (Get-SinePoints $s 96 160 157 22))

  $g.Dispose()
  return $bmp
}

function Get-PngBytes([System.Drawing.Bitmap]$bmp) {
  $ms = New-Object IO.MemoryStream
  $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
  return , $ms.ToArray()
}

$sizes = 16, 24, 32, 48, 64, 128, 256
$frames = @{}
foreach ($sz in $sizes) { $frames[$sz] = Render $sz }

# ICO: header, one 16-byte entry per frame, then the PNG frames (width/height 0 means 256).
$pngs = @($sizes | ForEach-Object { , (Get-PngBytes $frames[$_]) })
$ms = New-Object IO.MemoryStream
$bw = New-Object IO.BinaryWriter($ms)
$bw.Write([UInt16]0); $bw.Write([UInt16]1); $bw.Write([UInt16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $d = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
  $bw.Write([byte]$d); $bw.Write([byte]$d); $bw.Write([byte]0); $bw.Write([byte]0)
  $bw.Write([UInt16]1); $bw.Write([UInt16]32)
  $bw.Write([UInt32]$pngs[$i].Length); $bw.Write([UInt32]$offset)
  $offset += $pngs[$i].Length
}
foreach ($p in $pngs) { $bw.Write($p) }
$bw.Flush()
[IO.File]::WriteAllBytes($OutFile, $ms.ToArray())
Write-Host "wrote $OutFile"

if ($PreviewDir) {
  New-Item -ItemType Directory -Force $PreviewDir | Out-Null
  foreach ($sz in $sizes) { $frames[$sz].Save((Join-Path $PreviewDir "icon-$sz.png"), [System.Drawing.Imaging.ImageFormat]::Png) }
  $strip = New-Object System.Drawing.Bitmap(560, 600)
  $sg = [System.Drawing.Graphics]::FromImage($strip)
  $sg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
  $sg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 240, 240, 240))), 0, 0, 560, 300)
  $sg.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 32, 32, 32))), 0, 300, 560, 300)
  foreach ($band in 0, 300) {
    $x = 16
    foreach ($sz in 256, 64, 32, 16) { $sg.DrawImage($frames[$sz], $x, $band + 22, $sz, $sz); $x += $sz + 24 }
    # 16 and 32 magnified to 64 px to judge legibility.
    $sg.DrawImage($frames[16], 296, $band + 140, 64, 64)
    $sg.DrawImage($frames[32], 380, $band + 140, 64, 64)
  }
  $sg.Dispose()
  $strip.Save((Join-Path $PreviewDir 'preview.png'), [System.Drawing.Imaging.ImageFormat]::Png)
  Write-Host "previews in $PreviewDir"
}
foreach ($b in $frames.Values) { $b.Dispose() }
