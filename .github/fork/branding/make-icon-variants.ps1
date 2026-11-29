param([string]$Source, [string]$OutDir)
# Builds FlowNet's alternate app icons (Settings > Appearance > App Icon) from the approved logo:
# the same six colourways the inherited icon picker offers. Only the logo's glow is recoloured
# (hue, saturation and brightness of its coloured pixels); its dark and silver parts stay as they
# are. "Original" is the primary icon itself, so it gets a preview and a player tile, no
# alternate icon. Layers are split as in make-icons.ps1 (black back, un-premultiplied front).
#   powershell -File make-icon-variants.ps1 -Source flownet-logo-source.png -OutDir <Images.xcassets>
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$src = [System.Drawing.Bitmap]::FromFile($Source)

# Name, hue (degrees; $null keeps the logo's), saturation and brightness factors.
$variants = @(
  @{ Name = 'Original';   Hue = $null; Sat = 1.00; Val = 1.00 },
  @{ Name = 'ArcticBlue'; Hue = 200;   Sat = 1.00; Val = 1.00 },
  @{ Name = 'Emerald';    Hue = 150;   Sat = 0.95; Val = 0.95 },
  @{ Name = 'RoseGold';   Hue = 350;   Sat = 0.50; Val = 1.00 },
  @{ Name = 'Copper';     Hue = 26;    Sat = 0.80; Val = 0.85 },
  @{ Name = 'Graphite';   Hue = $null; Sat = 0.00; Val = 0.90 }
)

function Get-Recoloured($variant) {
  # 512 px covers the largest use (the 800x480 layer draws the logo at 432 px).
  $bmp = New-Object System.Drawing.Bitmap 512, 512, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.DrawImage($src, 0, 0, 512, 512); $g.Dispose()
  if ($variant.Hue -eq $null -and $variant.Sat -eq 1.0 -and $variant.Val -eq 1.0) { return $bmp }
  $rect = New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
  $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadWrite, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $bytes = New-Object byte[] ($data.Stride * $bmp.Height)
  [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
  for ($i = 0; $i -lt $bytes.Length; $i += 4) {
    $b = $bytes[$i] / 255.0; $gr = $bytes[$i + 1] / 255.0; $r = $bytes[$i + 2] / 255.0
    $max = [Math]::Max($r, [Math]::Max($gr, $b)); $min = [Math]::Min($r, [Math]::Min($gr, $b))
    if ($max -le 0) { continue }
    $s = ($max - $min) / $max
    if ($s -lt 0.12) { continue }   # dark and silver parts keep their colour
    $d = $max - $min
    if ($max -eq $r) { $h = 60 * ((($gr - $b) / $d) % 6) } elseif ($max -eq $gr) { $h = 60 * ((($b - $r) / $d) + 2) } else { $h = 60 * ((($r - $gr) / $d) + 4) }
    if ($h -lt 0) { $h += 360 }
    if ($variant.Hue -ne $null) { $h = $variant.Hue }
    $s = [Math]::Min(1.0, $s * $variant.Sat); $v = [Math]::Min(1.0, $max * $variant.Val)
    $c = $v * $s; $x = $c * (1 - [Math]::Abs((($h / 60) % 2) - 1)); $m = $v - $c
    switch ([int][Math]::Floor($h / 60) % 6) {
      0 { $rr = $c; $gg = $x; $bb = 0 } 1 { $rr = $x; $gg = $c; $bb = 0 } 2 { $rr = 0; $gg = $c; $bb = $x }
      3 { $rr = 0; $gg = $x; $bb = $c } 4 { $rr = $x; $gg = 0; $bb = $c } default { $rr = $c; $gg = 0; $bb = $x }
    }
    $bytes[$i] = [byte][Math]::Round(($bb + $m) * 255); $bytes[$i + 1] = [byte][Math]::Round(($gg + $m) * 255)
    $bytes[$i + 2] = [byte][Math]::Round(($rr + $m) * 255)
  }
  [System.Runtime.InteropServices.Marshal]::Copy($bytes, 0, $data.Scan0, $bytes.Length)
  $bmp.UnlockBits($data)
  return $bmp
}

function New-Canvas($logo, [int]$w, [int]$h, [double]$fraction, [int]$radius = 0) {
  $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
  if ($radius -gt 0) {
    $g.Clear([System.Drawing.Color]::Transparent)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $dd = 2 * $radius
    $path.AddArc(0, 0, $dd, $dd, 180, 90); $path.AddArc($w - $dd, 0, $dd, $dd, 270, 90)
    $path.AddArc($w - $dd, $h - $dd, $dd, $dd, 0, 90); $path.AddArc(0, $h - $dd, $dd, $dd, 90, 90); $path.CloseFigure()
    $g.FillPath([System.Drawing.Brushes]::Black, $path); $g.SetClip($path)
  } else { $g.Clear([System.Drawing.Color]::Black) }
  $side = [int][Math]::Round([Math]::Min($w, $h) * $fraction)
  $g.DrawImage($logo, (New-Object System.Drawing.Rectangle ([int](($w - $side) / 2)), ([int](($h - $side) / 2)), $side, $side))
  $g.Dispose()
  return $bmp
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

function Save-Png($bmp, [string]$path) {
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
}

function Save-Text([string]$text, [string]$path) {
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  [System.IO.File]::WriteAllText($path, $text + "`n", (New-Object System.Text.UTF8Encoding $false))
}

$info = '"info" : { "author" : "xcode", "version" : 1 }'
foreach ($variant in $variants) {
  $name = $variant.Name
  $logo = Get-Recoloured $variant
  if ($name -ne 'Original') {
    $stack = "$OutDir/FlowNetIcon$name.imagestack"
    Save-Text "{`n  `"layers`" : [ { `"filename`" : `"Front.imagestacklayer`" }, { `"filename`" : `"Back.imagestacklayer`" } ],`n  $info`n}" "$stack/Contents.json"
    foreach ($layer in 'Front', 'Back') {
      Save-Text "{`n  $info`n}" "$stack/$layer.imagestacklayer/Contents.json"
      Save-Text "{`n  `"images`" : [`n    { `"idiom`" : `"tv`", `"filename`" : `"content.png`", `"scale`" : `"1x`" },`n    { `"idiom`" : `"tv`", `"filename`" : `"content@2x.png`", `"scale`" : `"2x`" }`n  ],`n  $info`n}" "$stack/$layer.imagestacklayer/Content.imageset/Contents.json"
    }
    foreach ($f in @(@{ N = 'content.png'; W = 400; H = 240 }, @{ N = 'content@2x.png'; W = 800; H = 480 })) {
      $front = Split-Front (New-Canvas $logo $f.W $f.H 0.90)
      Save-Png $front "$stack/Front.imagestacklayer/Content.imageset/$($f.N)"; $front.Dispose()
      $back = New-Object System.Drawing.Bitmap $f.W, $f.H, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
      $g = [System.Drawing.Graphics]::FromImage($back); $g.Clear([System.Drawing.Color]::Black); $g.Dispose()
      Save-Png $back "$stack/Back.imagestacklayer/Content.imageset/$($f.N)"; $back.Dispose()
    }
  }
  # The picker's preview tile and the built-in player's tile.
  $preview = New-Canvas $logo 256 256 1.0 40
  Save-Png $preview "$OutDir/FlowNetIconPreview$name.imageset/preview.png"; $preview.Dispose()
  Save-Text "{`n  `"images`" : [ { `"filename`" : `"preview.png`", `"idiom`" : `"universal`" } ],`n  $info`n}" "$OutDir/FlowNetIconPreview$name.imageset/Contents.json"
  $tileName = "player_flownet_$($name.ToLower())"
  $tile = New-Canvas $logo 128 128 0.92 28
  Save-Png $tile "$OutDir/$tileName.imageset/$tileName.png"; $tile.Dispose()
  Save-Text "{`n  `"images`" : [ { `"filename`" : `"$tileName.png`", `"idiom`" : `"universal`" } ],`n  $info`n}" "$OutDir/$tileName.imageset/Contents.json"
  $logo.Dispose()
  "built $name"
}
$src.Dispose()
