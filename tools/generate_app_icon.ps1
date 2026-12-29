# Generates the Bible Quick launcher icon set without external dependencies.
# Palette follows the app brand (AppPalette): umber ink background, warm paper
# pages, gilded page edges and a gold ribbon bookmark.
# Usage: powershell -ExecutionPolicy Bypass -File tools\generate_app_icon.ps1
param(
    [string]$Root = (Split-Path $PSScriptRoot -Parent)
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$branding = Join-Path $Root "assets\branding"
New-Item -ItemType Directory -Force $branding | Out-Null

# --- Brand palette (mirrors AppPalette in lib/ui/app_theme.dart) -------------
$BgCenter = [System.Drawing.Color]::FromArgb(255, 0x3D, 0x27, 0x14)
$BgEdge = [System.Drawing.Color]::FromArgb(255, 0x12, 0x0C, 0x08)
$AdaptiveBg = [System.Drawing.Color]::FromArgb(255, 0x1C, 0x13, 0x0C)
$GoldBright = [System.Drawing.Color]::FromArgb(255, 0xF6, 0xE0, 0xA0)
$GoldMid = [System.Drawing.Color]::FromArgb(255, 0xD4, 0xA6, 0x50)
$GoldDeep = [System.Drawing.Color]::FromArgb(255, 0xA9, 0x76, 0x2B)
$PaperTop = [System.Drawing.Color]::FromArgb(255, 0xFF, 0xF8, 0xE9)
$PaperBottom = [System.Drawing.Color]::FromArgb(255, 0xE9, 0xD9, 0xBA)
$InkLine = [System.Drawing.Color]::FromArgb(150, 0x9C, 0x82, 0x53)
$GutterLine = [System.Drawing.Color]::FromArgb(170, 0x8B, 0x6C, 0x33)
$GoldStroke = [System.Drawing.Color]::FromArgb(230, 0xC7, 0x9A, 0x3E)
$Ring = [System.Drawing.Color]::FromArgb(80, 0xD4, 0xA6, 0x50)

function C([System.Drawing.Color]$c, [int]$alpha) {
    return [System.Drawing.Color]::FromArgb($alpha, $c.R, $c.G, $c.B)
}

function New-LeftBlockPath {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.StartFigure()
    $p.AddBezier(512, 406, 438, 352, 330, 332, 228, 360)
    $p.AddLine(228, 360, 220, 706)
    $p.AddBezier(220, 706, 330, 698, 438, 724, 512, 770)
    $p.CloseFigure()
    return $p
}

function New-RightBlockPath {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.StartFigure()
    $p.AddBezier(512, 406, 586, 352, 694, 332, 796, 360)
    $p.AddLine(796, 360, 804, 706)
    $p.AddBezier(804, 706, 694, 698, 586, 724, 512, 770)
    $p.CloseFigure()
    return $p
}

function New-LeftPagePath {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.StartFigure()
    $p.AddBezier(512, 372, 438, 318, 330, 298, 232, 326)
    $p.AddLine(232, 326, 224, 676)
    $p.AddBezier(224, 676, 330, 664, 438, 690, 512, 736)
    $p.CloseFigure()
    return $p
}

function New-RightPagePath {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.StartFigure()
    $p.AddBezier(512, 372, 586, 318, 694, 298, 792, 326)
    $p.AddLine(792, 326, 800, 676)
    $p.AddBezier(800, 676, 694, 664, 586, 690, 512, 736)
    $p.CloseFigure()
    return $p
}

function New-RibbonPath {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.StartFigure()
    $p.AddLine(516, 362, 562, 362)
    $p.AddLine(562, 362, 562, 812)
    $p.AddLine(562, 812, 539, 782)
    $p.AddLine(539, 782, 516, 812)
    $p.CloseFigure()
    return $p
}

function New-ThreeStopBrush([single]$y1, [single]$y2, [System.Drawing.Color]$c1, [System.Drawing.Color]$c2, [System.Drawing.Color]$c3) {
    $b = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.PointF]::new(0, $y1),
        [System.Drawing.PointF]::new(0, $y2),
        $c1, $c3)
    $blend = New-Object System.Drawing.Drawing2D.ColorBlend(3)
    $blend.Colors = @($c1, $c2, $c3)
    $blend.Positions = @(0.0, 0.45, 1.0)
    $b.InterpolationColors = $blend
    return $b
}

# Draws the emblem in design coordinates (1024x1024, emblem center ~ (512, 556)).
function Draw-Emblem($g, [single]$scale, [bool]$mono) {
    $state = $g.Save()
    $g.TranslateTransform(512, 512)
    $g.ScaleTransform($scale, $scale)
    $g.TranslateTransform(-512, -556)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

    $leftBlock = New-LeftBlockPath
    $rightBlock = New-RightBlockPath
    $leftPage = New-LeftPagePath
    $rightPage = New-RightPagePath
    $ribbon = New-RibbonPath

    $allPaths = @($leftBlock, $rightBlock, $leftPage, $rightPage, $ribbon)

    if ($mono) {
        $white = [System.Drawing.Color]::White
        foreach ($p in $allPaths) {
            $brush = [System.Drawing.SolidBrush]::new($white)
            $g.FillPath($brush, $p)
            $brush.Dispose()
        }
        foreach ($p in $allPaths) { $p.Dispose() }
        $g.Restore($state)
        return
    }

    # Soft drop shadow under the book.
    $shadowPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $shadowPath.AddEllipse(212, 690, 600, 130)
    $shadowBrush = New-Object System.Drawing.Drawing2D.PathGradientBrush($shadowPath)
    $shadowBrush.CenterColor = [System.Drawing.Color]::FromArgb(110, 0, 0, 0)
    $shadowBrush.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
    $g.FillPath($shadowBrush, $shadowPath)
    $shadowBrush.Dispose()
    $shadowPath.Dispose()

    # Gilded page block (edges peeking under the paper pages).
    $blockBrush = New-ThreeStopBrush 330 790 $GoldBright $GoldMid $GoldDeep
    $g.FillPath($blockBrush, $leftBlock)
    $g.FillPath($blockBrush, $rightBlock)
    $blockBrush.Dispose()

    # Paper pages.
    $pageBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.PointF]::new(0, 300),
        [System.Drawing.PointF]::new(0, 740),
        $PaperTop, $PaperBottom)
    $g.FillPath($pageBrush, $leftPage)
    $g.FillPath($pageBrush, $rightPage)
    $pageBrush.Dispose()

    # Gutter shading: pages darken slightly toward the spine.
    $gutterClip = $g.Save()
    $g.SetClip($leftPage)
    $gh1 = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.PointF]::new(440, 0),
        [System.Drawing.PointF]::new(512, 0),
        [System.Drawing.Color]::FromArgb(0, 160, 132, 88),
        [System.Drawing.Color]::FromArgb(130, 160, 132, 88))
    $g.FillRectangle($gh1, 440, 290, 72, 460)
    $gh1.Dispose()
    $g.Restore($gutterClip)
    $gutterClip = $g.Save()
    $g.SetClip($rightPage)
    $gh2 = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.PointF]::new(512, 0),
        [System.Drawing.PointF]::new(584, 0),
        [System.Drawing.Color]::FromArgb(130, 160, 132, 88),
        [System.Drawing.Color]::FromArgb(0, 160, 132, 88))
    $g.FillRectangle($gh2, 512, 290, 72, 460)
    $gh2.Dispose()
    $g.Restore($gutterClip)

    # Subtle text lines on the pages.
    $linePen = [System.Drawing.Pen]::new($InkLine, 14)
    $linePen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $linePen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    foreach ($y in @(470, 528, 586)) {
        $g.DrawLine($linePen, 300, $y, 452, $y)
        $g.DrawLine($linePen, 572, $y, 724, $y)
    }
    $g.DrawLine($linePen, 386, 644, 452, 644)
    $g.DrawLine($linePen, 572, 644, 638, 644)
    $linePen.Dispose()

    # Gilded outline of both pages and the spine.
    $strokePen = [System.Drawing.Pen]::new($GoldStroke, 7)
    $strokePen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $g.DrawPath($strokePen, $leftPage)
    $g.DrawPath($strokePen, $rightPage)
    $strokePen.Dispose()

    $gutterPen = [System.Drawing.Pen]::new($GutterLine, 6)
    $gutterPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $gutterPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine($gutterPen, 512, 374, 512, 734)
    $gutterPen.Dispose()

    # Gold ribbon bookmark.
    $ribbonBrush = New-ThreeStopBrush 360 812 $GoldBright $GoldMid $GoldDeep
    $g.FillPath($ribbonBrush, $ribbon)
    $ribbonBrush.Dispose()
    $ribbonPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(110, 0x7A, 0x54, 0x18), 4)
    $ribbonPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $g.DrawPath($ribbonPen, $ribbon)
    $ribbonPen.Dispose()
    $hiPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(170, 0xFF, 0xF2, 0xC8), 5)
    $hiPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $hiPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine($hiPen, 528, 382, 528, 780)
    $hiPen.Dispose()

    foreach ($p in $allPaths) { $p.Dispose() }
    $g.Restore($state)
}

function Draw-Background($g) {
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

    # Smooth vertical umber gradient (top warm ink -> bottom near-black umber).
    $bg = New-ThreeStopBrush 0 1024 ([System.Drawing.Color]::FromArgb(255, 0x30, 0x1F, 0x11)) ([System.Drawing.Color]::FromArgb(255, 0x22, 0x17, 0x0E)) ([System.Drawing.Color]::FromArgb(255, 0x11, 0x0B, 0x07))
    $g.FillRectangle($bg, 0, 0, 1024, 1024)
    $bg.Dispose()

    # Fine gilded ring.
    $ringPen = [System.Drawing.Pen]::new($Ring, 6)
    $g.DrawEllipse($ringPen, 64, 64, 896, 896)
    $ringPen.Dispose()
}
function New-Canvas([int]$size, [bool]$transparent) {
    $bmp = [System.Drawing.Bitmap]::new($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    if ($transparent) {
        $g.Clear([System.Drawing.Color]::Transparent)
    } else {
        $g.Clear($BgEdge)
    }
    return @{ Bitmap = $bmp; Graphics = $g }
}

function Render-Full([int]$size) {
    $c = New-Canvas $size $false
    $g = $c.Graphics
    Draw-Background $g
    Draw-Emblem $g 1.0 $false
    $g.Dispose()
    return $c.Bitmap
}

function Render-Transparent([single]$scale, [bool]$mono, [int]$size) {
    $c = New-Canvas $size $true
    $g = $c.Graphics
    Draw-Emblem $g $scale $mono
    $g.Dispose()
    return $c.Bitmap
}

function Resize-Bitmap($source, [int]$w, [int]$h) {
    $bmp = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $attrs = [System.Drawing.Imaging.ImageAttributes]::new()
    $attrs.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
    $dest = [System.Drawing.Rectangle]::new(0, 0, $w, $h)
    $g.DrawImage($source, $dest, 0, 0, $source.Width, $source.Height, [System.Drawing.GraphicsUnit]::Pixel, $attrs)
    $attrs.Dispose()
    $g.Dispose()
    return $bmp
}

function Bytes-ToPngStream($bmp) {
    $ms = [System.IO.MemoryStream]::new()
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    return $ms
}

# 1) Master assets.
$full = Render-Full 1024
$full.Save((Join-Path $branding "app_icon.png"), [System.Drawing.Imaging.ImageFormat]::Png)

$foreground = Render-Transparent 0.86 $false 1024
$foreground.Save((Join-Path $branding "app_icon_foreground.png"), [System.Drawing.Imaging.ImageFormat]::Png)

$monochrome = Render-Transparent 0.86 $true 1024
$monochrome.Save((Join-Path $branding "app_icon_monochrome.png"), [System.Drawing.Imaging.ImageFormat]::Png)

# Maskable web icon: full background with the emblem inside the safe zone.
$mc = New-Canvas 1024 $false
Draw-Background $mc.Graphics
Draw-Emblem $mc.Graphics 0.86 $false
$mc.Graphics.Dispose()
$maskable = $mc.Bitmap

# 2) Windows .ico (PNG-compressed entries).
$icoSizes = @(16, 24, 32, 48, 64, 128, 256)
$entries = @()
foreach ($s in $icoSizes) {
    $rs = Resize-Bitmap $full $s $s
    $ms = Bytes-ToPngStream $rs
    $entries += @{ Size = $s; Bytes = $ms.ToArray() }
    $ms.Dispose()
    $rs.Dispose()
}
$icoPath = Join-Path $Root "windows\runner\resources\app_icon.ico"
$fs = [System.IO.File]::Create($icoPath)
$bw = [System.IO.BinaryWriter]::new($fs)
$bw.Write([UInt16]0)
$bw.Write([UInt16]1)
$bw.Write([UInt16]$entries.Count)
$offset = 6 + 16 * $entries.Count
foreach ($e in $entries) {
    $dim = $e.Size
    if ($dim -ge 256) { $dim = 0 }
    $bw.Write([byte]$dim)
    $bw.Write([byte]$dim)
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32]$e.Bytes.Length)
    $bw.Write([UInt32]$offset)
    $offset += $e.Bytes.Length
}
foreach ($e in $entries) { $bw.Write($e.Bytes) }
$bw.Dispose()
$fs.Dispose()

# 3) Web icons and favicon.
$webIcons = Join-Path $Root "web\icons"
New-Item -ItemType Directory -Force $webIcons | Out-Null
foreach ($spec in @(
    @{ Src = $full; Path = (Join-Path $webIcons "Icon-192.png"); Size = 192 },
    @{ Src = $full; Path = (Join-Path $webIcons "Icon-512.png"); Size = 512 },
    @{ Src = $maskable; Path = (Join-Path $webIcons "Icon-maskable-192.png"); Size = 192 },
    @{ Src = $maskable; Path = (Join-Path $webIcons "Icon-maskable-512.png"); Size = 512 },
    @{ Src = $full; Path = (Join-Path $Root "web\favicon.png"); Size = 64 }
)) {
    $r = Resize-Bitmap $spec.Src $spec.Size $spec.Size
    $r.Save($spec.Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $r.Dispose()
}

$full.Dispose()
$foreground.Dispose()
$monochrome.Dispose()
$maskable.Dispose()

Write-Host "Launcher icons generated:"
Write-Host "  assets/branding/app_icon.png (1024x1024)"
Write-Host "  assets/branding/app_icon_foreground.png (1024x1024, transparent)"
Write-Host "  assets/branding/app_icon_monochrome.png (1024x1024, transparent)"
Write-Host "  windows/runner/resources/app_icon.ico"
Write-Host "  web/icons/*.png, web/favicon.png"
