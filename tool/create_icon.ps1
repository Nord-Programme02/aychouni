Add-Type -AssemblyName System.Drawing

$srcPath = Join-Path $PSScriptRoot "..\1792711832777.png"
$icoPath = Join-Path $PSScriptRoot "..\windows\runner\resources\app_icon.ico"
$pngOutPath = Join-Path $PSScriptRoot "..\assets\app_icon.png"

$src = [System.Drawing.Bitmap]::FromFile((Resolve-Path $srcPath).Path)

# The icon badge is centered roughly around (694, 384) with width ~720 and height ~740.
# We crop a clean square of 748x748 centered at (694, 384)
$cropSize = 748
$cropX = [Math]::Max(0, [int](694 - ($cropSize / 2)))
$cropY = [Math]::Max(0, [int](384 - ($cropSize / 2)))

if ($cropX + $cropSize -gt $src.Width) { $cropX = $src.Width - $cropSize }
if ($cropY + $cropSize -gt $src.Height) { $cropY = $src.Height - $cropSize }

Write-Host "Cropping rect: X=$cropX, Y=$cropY, W=$cropSize, H=$cropSize from $($src.Width)x$($src.Height)"

$cropped = New-Object System.Drawing.Bitmap($cropSize, $cropSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($cropped)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::Transparent)

$srcRect = New-Object System.Drawing.Rectangle($cropX, $cropY, $cropSize, $cropSize)
$destRect = New-Object System.Drawing.Rectangle(0, 0, $cropSize, $cropSize)
$g.DrawImage($src, $destRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()

# Ensure assets dir exists
$assetsDir = Split-Path $pngOutPath -Parent
if (-not (Test-Path $assetsDir)) { New-Item -ItemType Directory -Path $assetsDir -Force }

# Save high-res PNG to assets/app_icon.png
$cropped.Save($pngOutPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Host "Saved high-res PNG to $pngOutPath"

# Prepare ICO with multiple sizes: 256, 128, 64, 48, 32, 16
$sizes = @(256, 128, 64, 48, 32, 16)
$pngByteList = @()

foreach ($s in $sizes) {
    $resized = New-Object System.Drawing.Bitmap($s, $s, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $gr = [System.Drawing.Graphics]::FromImage($resized)
    $gr.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $gr.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $gr.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $gr.Clear([System.Drawing.Color]::Transparent)
    $gr.DrawImage($cropped, 0, 0, $s, $s)
    $gr.Dispose()

    $ms = New-Object System.IO.MemoryStream
    $resized.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngByteList += ,@($s, $ms.ToArray())
    $ms.Dispose()
    $resized.Dispose()
}

$cropped.Dispose()
$src.Dispose()

# Build ICO binary
$fs = [System.IO.File]::Create($icoPath)
$bw = New-Object System.IO.BinaryWriter($fs)

# ICONDIR header: reserved (0), type (1 = icon), count (N)
$bw.Write([uint16]0)
$bw.Write([uint16]1)
$bw.Write([uint16]$sizes.Count)

# Calculate image data start offset = 6 + (16 * count)
$offset = 6 + (16 * $sizes.Count)

foreach ($item in $pngByteList) {
    $s = $item[0]
    $data = $item[1]
    
    # width (0 for 256)
    $w = if ($s -eq 256) { [byte]0 } else { [byte]$s }
    $h = if ($s -eq 256) { [byte]0 } else { [byte]$s }
    
    $bw.Write($w)
    $bw.Write($h)
    $bw.Write([byte]0) # color count
    $bw.Write([byte]0) # reserved
    $bw.Write([uint16]1) # color planes
    $bw.Write([uint16]32) # bpp
    $bw.Write([uint32]$data.Length) # data size
    $bw.Write([uint32]$offset) # offset
    
    $offset += $data.Length
}

foreach ($item in $pngByteList) {
    $data = $item[1]
    $bw.Write($data)
}

$bw.Flush()
$bw.Close()
$fs.Close()

Write-Host "Successfully generated ICO at $icoPath with sizes: $($sizes -join ', ')"
