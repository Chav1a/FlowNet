param([string]$Source, [string]$OutDir)
# Builds FlowNet TV's tvOS brand assets from the approved logo, without redrawing it.
# The logo's background is pure black, so the artwork is split exactly into:
#   back layer  = solid black
#   front layer = artwork un-premultiplied against black (alpha = max channel)
# Flattened, front over back reproduces the original pixels; the layers give native parallax.
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$src = [System.Drawing.Bitmap]::FromFile($Source)

function New-Canvas([int]$w, [int]$h, [double]$logoFraction) {
  $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.Clear([System.Drawing.Color]::Black)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  $side = [int][Math]::Round([Math]::Min($w, $h) * $logoFraction)
  $x = [int](($w - $side) / 2); $y = [int](($h - $side) / 2)


  $g.DrawImage($src, (New-Object System.Drawing.Rectangle $x, $y, $side, $side))
  $g.Dispose()
  return $bmp
}

function Save-Png($bmp, [string]$path) {
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
}

function Split-Front($bmp) {
  $rect = New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
  $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadWrite, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $bytes = New-Object byte[] ($data.Stride * $bmp.Height)
  [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
  for ($i = 0; $i -lt $bytes.Length; $i += 4) {
    $b = $bytes[$i]; $gr = $bytes[$i + 1]; $r = $bytes[$i + 2]
    $a = [Math]::Max($r, [Math]::Max($gr, $b))
    if ($a -eq 0) { $bytes[$i] = 0; $bytes[$i + 1] = 0; $bytes[$i + 2] = 0; $bytes[$i + 3] = 0; continue }
    $bytes[$i] = [byte][Math]::Min(255, [Math]::Round($b * 255.0 / $a))
    $bytes[$i + 1] = [byte][Math]::Min(255, [Math]::Round($gr * 255.0 / $a))
    $bytes[$i + 2] = [byte][Math]::Min(255, [Math]::Round($r * 255.0 / $a))
    $bytes[$i + 3] = [byte]$a
  }
  [System.Runtime.InteropServices.Marshal]::Copy($bytes, 0, $data.Scan0, $bytes.Length)
  $bmp.UnlockBits($data)
  return $bmp
}

function New-Black([int]$w, [int]$h) {
  $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::Black); $g.Dispose()
  return $bmp
}

# App icon layers. The logo square fills 90% of the icon height, so the artwork (about 78% of the
# square, glow included) keeps a ~15% margin that stays clear of the focus scale and parallax crop.
$fraction = 0.90
$stacks = @(
  @{ Dir = 'FlowNet App Icon.imagestack'; Files = @(@{ N = 'content.png'; W = 400; H = 240 }, @{ N = 'content@2x.png'; W = 800; H = 480 }) },
  @{ Dir = 'FlowNet App Icon - App Store.imagestack'; Files = @(@{ N = 'content.png'; W = 1280; H = 768 }) }
)
foreach ($s in $stacks) {
  foreach ($f in $s.Files) {
    $front = Split-Front (New-Canvas $f.W $f.H $fraction)
    Save-Png $front "$OutDir/AppIcon.brandassets/$($s.Dir)/Front.imagestacklayer/Content.imageset/$($f.N)"; $front.Dispose()
    $back = New-Black $f.W $f.H
    Save-Png $back "$OutDir/AppIcon.brandassets/$($s.Dir)/Back.imagestacklayer/Content.imageset/$($f.N)"; $back.Dispose()
  }
}

# Static Top Shelf images (shown when the extension has nothing to show): the logo on black.
foreach ($t in @(
  @{ D = 'Top Shelf Image.imageset'; N = 'content.png'; W = 1920; H = 720 },
  @{ D = 'Top Shelf Image.imageset'; N = 'content@2x.png'; W = 3840; H = 1440 },
  @{ D = 'Top Shelf Image Wide.imageset'; N = 'content.png'; W = 2320; H = 720 },
  @{ D = 'Top Shelf Image Wide.imageset'; N = 'content@2x.png'; W = 4640; H = 1440 })) {
  $bmp = New-Canvas $t.W $t.H 0.80
  Save-Png $bmp "$OutDir/AppIcon.brandassets/$($t.D)/$($t.N)"; $bmp.Dispose()
}

# Launch splash (aspect-fit on the splash background colour): the logo, transparent around it.
foreach ($p in @(@{ N = 'image.png'; S = 2048 }, @{ N = 'image@2x.png'; S = 2048 }, @{ N = 'image@3x.png'; S = 2048 })) {
  $bmp = Split-Front (New-Canvas $p.S $p.S 0.42)
  Save-Png $bmp "$OutDir/SplashScreenLegacy.imageset/$($p.N)"; $bmp.Dispose()
}

# Bundle icon file (CFBundleIconFile) and README artwork.
$bmp = New-Canvas 1024 1024 1.0; Save-Png $bmp "$OutDir/AppIcon.png"; $bmp.Dispose()
$bmp = New-Canvas 512 512 1.0; Save-Png $bmp "$OutDir/flownet-logo.png"; $bmp.Dispose()

# Self-check: flatten each icon's front over black and compare with a direct render.
$ok = $true
foreach ($sz in @(@(400, 240), @(800, 480), @(1280, 768))) {
  $ref = New-Canvas $sz[0] $sz[1] $fraction
  $dir = if ($sz[0] -eq 1280) { 'FlowNet App Icon - App Store.imagestack' } else { 'FlowNet App Icon.imagestack' }
  $name = if ($sz[0] -eq 800) { 'content@2x.png' } else { 'content.png' }
  $front = [System.Drawing.Bitmap]::FromFile("$OutDir/AppIcon.brandassets/$dir/Front.imagestacklayer/Content.imageset/$name")
  $maxDiff = 0
  for ($y = 0; $y -lt $sz[1]; $y += 3) { for ($x = 0; $x -lt $sz[0]; $x += 3) {
    $c = $front.GetPixel($x, $y); $r = $ref.GetPixel($x, $y)
    foreach ($pair in @(@($c.R, $r.R), @($c.G, $r.G), @($c.B, $r.B))) {
      $d = [Math]::Abs([Math]::Round($pair[0] * $c.A / 255.0) - $pair[1]); if ($d -gt $maxDiff) { $maxDiff = $d } } } }
  "flatten check $($sz[0])x$($sz[1]): max channel difference $maxDiff"
  if ($maxDiff -gt 2) { $ok = $false }
  $front.Dispose(); $ref.Dispose()
}
if (-not $ok) { throw 'Flattened icon differs from the artwork' }

$src.Dispose()

