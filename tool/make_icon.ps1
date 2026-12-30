# Draws the app icon: windows/runner/resources/app_icon.ico and assets/icon.png. Run it only after changing the drawing.
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
function Draw([int]$s) {
  $b = New-Object Drawing.Bitmap $s, $s, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
  $g.ScaleTransform($s / 512.0, $s / 512.0)
  $orange = New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml('#F28C28'))
  $dark = [Drawing.ColorTranslator]::FromHtml('#1A1206')
  $tile = New-Object Drawing.Drawing2D.GraphicsPath
  $tile.AddArc(0, 0, 224, 224, 180, 90); $tile.AddArc(288, 0, 224, 224, 270, 90)
  $tile.AddArc(288, 288, 224, 224, 0, 90); $tile.AddArc(0, 288, 224, 224, 90, 90); $tile.CloseFigure()
  $g.FillPath($orange, $tile)
  # Small pictures get a bigger arrow, so it can still be seen.
  $k = if ($s -le 32) { 1.3 } elseif ($s -le 64) { 1.15 } else { 1.0 }
  $g.TranslateTransform(256, 256); $g.ScaleTransform($k, $k); $g.TranslateTransform(-256, -260)
  $pen = New-Object Drawing.Pen $dark, 36
  $pen.LineJoin = 'Round'; $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
  $head = [Drawing.PointF[]]@((New-Object Drawing.PointF 146, 190), (New-Object Drawing.PointF 366, 190), (New-Object Drawing.PointF 256, 318))
  $g.FillPolygon((New-Object Drawing.SolidBrush $dark), $head); $g.DrawPolygon($pen, $head)
  $pen.Width = 44
  $g.DrawLine($pen, 256, 110, 256, 200); $g.DrawLine($pen, 140, 408, 372, 408)
  $g.Dispose(); $b
}
function Png($b) { $m = New-Object IO.MemoryStream; $b.Save($m, [Drawing.Imaging.ImageFormat]::Png); , $m.ToArray() }
# Uncompressed picture as .ico files want it: header with double height, rows from the bottom, then an empty mask.
function Dib($b) {
  $s = $b.Width; $m = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $m
  $w.Write([int]40); $w.Write([int]$s); $w.Write([int]($s * 2)); $w.Write([int16]1); $w.Write([int16]32)
  foreach ($i in 1..6) { $w.Write([int]0) }
  for ($y = $s - 1; $y -ge 0; $y--) { for ($x = 0; $x -lt $s; $x++) { $w.Write($b.GetPixel($x, $y).ToArgb()) } }
  $w.Write((New-Object byte[] ([int][Math]::Ceiling($s / 32) * 4 * $s))); , $m.ToArray()
}
$sizes = 16, 20, 24, 32, 40, 48, 64, 256
$parts = @{}; foreach ($s in $sizes) { $p = Draw $s; $parts[$s] = if ($s -eq 256) { Png $p } else { Dib $p } }
$out = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $out
$w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]$sizes.Count); $at = 6 + 16 * $sizes.Count
foreach ($s in $sizes) {
  $w.Write([byte]($s % 256)); $w.Write([byte]($s % 256)); $w.Write([int16]0); $w.Write([int16]1); $w.Write([int16]32)
  $w.Write([int]$parts[$s].Length); $w.Write([int]$at); $at += $parts[$s].Length
}
foreach ($s in $sizes) { $w.Write([byte[]]$parts[$s]) }
[IO.File]::WriteAllBytes("$root\windows\runner\resources\app_icon.ico", $out.ToArray())
[IO.File]::WriteAllBytes("$root\assets\icon.png", (Png (Draw 256)))
"icon: $($out.Length) bytes, $($sizes.Count) sizes"
