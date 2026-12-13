# slim_apk.ps1 - Godot APK post-build slimmer (rewritten 2026-12-05)
#
# Problem: Godot 4 injects android:extractNativeLibs="false" into the merged manifest when
# minSdk <= 29. With that flag, AGP stores every .so uncompressed (STORED), producing an
# 84MB APK (libgodot_android.so is 82MB).
#
# Fix: flip the compiled manifest attribute to "true" (legacy extraction behaviour - exactly
# what the previously shipped 32MB builds used), then rebuild the APK zip so .so files are
# Deflate-compressed, zipalign and re-sign with the same Godot debug keystore so that
# `adb install -r` keeps working.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File slim_apk.ps1 -ApkPath <in.apk> [-OutApk <out.apk>]

param(
    [Parameter(Mandatory = $true)][string]$ApkPath,
    [string]$OutApk    = "",
    [string]$Aapt2      = "$env:USERPROFILE\dev-tools\android-sdk\build-tools\34.0.0\aapt2.exe",
    [string]$Zipalign   = "$env:USERPROFILE\dev-tools\android-sdk\build-tools\34.0.0\zipalign.exe",
    [string]$Apksigner  = "$env:USERPROFILE\dev-tools\android-sdk\build-tools\34.0.0\apksigner.bat",
    [string]$JavaHome   = "$env:USERPROFILE\dev-tools\jdk-17.0.20.1+1",
    [string]$Keystore   = "$env:APPDATA\Godot\keystores\debug.keystore",
    [string]$KeyAlias   = "androiddebugkey",
    [string]$StorePass  = "android",
    [string]$TempRoot   = "D:\_slimapk_tmp"
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not (Test-Path $ApkPath)) { throw "APK not found: $ApkPath" }
$ApkPath = (Resolve-Path $ApkPath).Path
if (-not $OutApk) { $OutApk = [IO.Path]::Combine((Split-Path $ApkPath), [IO.Path]::GetFileNameWithoutExtension($ApkPath) + "-slimmed.apk") }

$origSize = (Get-Item $ApkPath).Length
Write-Host ("[slim] input : {0} ({1:N2} MB)" -f $ApkPath, ($origSize / 1MB))

# ---------------------------------------------------------------- AXML helpers
function Get-AxmlStringPool([byte[]]$b, [int]$poolOff) {
    $hdrSize     = [BitConverter]::ToUInt16($b, $poolOff + 2)
    $stringCount = [BitConverter]::ToUInt32($b, $poolOff + 8)
    $flags       = [BitConverter]::ToUInt32($b, $poolOff + 16)
    $stringsBase = [BitConverter]::ToUInt32($b, $poolOff + 20)
    $isUtf8      = ($flags -band 0x100) -ne 0
    $list = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $stringCount; $i++) {
        $off = [BitConverter]::ToUInt32($b, $poolOff + $hdrSize + $i * 4)
        $p = $poolOff + $stringsBase + $off
        if ($isUtf8) {
            $len16 = [int]$b[$p]; $p++
            if (($len16 -band 0x80) -ne 0) { $len16 = (($len16 -band 0x7F) -shl 8) -bor $b[$p]; $p++ }
            $len8 = [int]$b[$p]; $p++
            if (($len8 -band 0x80) -ne 0) { $len8 = (($len8 -band 0x7F) -shl 8) -bor $b[$p]; $p++ }
            $s = [Text.Encoding]::UTF8.GetString($b, $p, $len8)
        } else {
            $len = [int][BitConverter]::ToUInt16($b, $p); $p += 2
            if (($len -band 0x8000) -ne 0) {
                $len = (($len -band 0x7FFF) -shl 16) -bor [BitConverter]::ToUInt16($b, $p); $p += 2
            }
            $s = [Text.Encoding]::Unicode.GetString($b, $p, $len * 2)
        }
        [void]$list.Add($s)
    }
    return , $list
}

function Set-AxmlExtractNativeLibsTrue([byte[]]$b, [string]$attrName = "extractNativeLibs") {
    # Walk the AXML chunks, find the attribute by name, force its boolean value to true.
    if ([BitConverter]::ToUInt16($b, 0) -ne 0x0003) { throw "Not a binary AndroidManifest.xml (AXML)" }
    $poolOff = [BitConverter]::ToUInt16($b, 2)
    if ([BitConverter]::ToUInt16($b, $poolOff) -ne 0x0001) { throw "String pool chunk not found at expected offset" }
    $strings = Get-AxmlStringPool $b $poolOff
    $targetIdx = -1
    for ($i = 0; $i -lt $strings.Count; $i++) {
        if ($strings[$i] -eq $attrName) { $targetIdx = $i; break }
    }
    if ($targetIdx -lt 0) { return "absent" }

    $off = [BitConverter]::ToUInt16($b, 2)
    while ($off -lt ($b.Length - 8)) {
        $type = [BitConverter]::ToUInt16($b, $off)
        $csz  = [BitConverter]::ToUInt32($b, $off + 4)
        if ($csz -le 0) { break }
        if ($type -eq 0x0102) {   # START_ELEMENT
            $attrStart = [BitConverter]::ToUInt16($b, $off + 24)
            $attrSize  = [BitConverter]::ToUInt16($b, $off + 26)
            $attrCount = [BitConverter]::ToUInt16($b, $off + 28)
            $base = $off + 16 + $attrStart
            for ($a = 0; $a -lt $attrCount; $a++) {
                $ao = $base + $a * $attrSize
                $nameIdx = [BitConverter]::ToUInt32($b, $ao + 4)
                if ($nameIdx -eq $targetIdx) {
                    $dataType = $b[$ao + 15]
                    $oldVal   = [BitConverter]::ToUInt32($b, $ao + 16)
                    $oldText  = if ($oldVal -eq 0xFFFFFFFF) { "true" } elseif ($oldVal -eq 0) { "false" } else { "0x{0:X}" -f $oldVal }
                    if ($dataType -ne 0x12) { throw "extractNativeLibs attribute is not a boolean (dataType=0x$('{0:X2}' -f $dataType))" }
                    # boolean true == 0xFFFFFFFF
                    for ($k = 0; $k -lt 4; $k++) { $b[$ao + 16 + $k] = 0xFF }
                    return $oldText
                }
            }
        }
        $off += $csz
    }
    return "not-found"
}

# ---------------------------------------------------------------- 1. read manifest
$src = [IO.Compression.ZipFile]::OpenRead($ApkPath)
try {
    $mEntry = $src.GetEntry("AndroidManifest.xml")
    if ($null -eq $mEntry) { throw "AndroidManifest.xml not found inside APK" }
    $ms = New-Object IO.MemoryStream
    $st = $mEntry.Open(); $st.CopyTo($ms); $st.Close()
    $manifestBytes = $ms.ToArray()
} finally { $src.Dispose() }

$before = Set-AxmlExtractNativeLibsTrue $manifestBytes
Write-Host "[slim] extractNativeLibs: $before -> true"
if ($before -eq "absent" -or $before -eq "not-found") {
    throw "extractNativeLibs attribute not found; refusing to rebuild (would produce an uninstallable APK)"
}
if ($before -eq "true") {
    Write-Host "[slim] manifest already 'true'; will only recompress."
}

# ---------------------------------------------------------------- 2. rebuild zip
New-Item -ItemType Directory -Force -Path $TempRoot | Out-Null
$work = Join-Path $TempRoot ("slim_" + (Get-Random))
New-Item -ItemType Directory -Force -Path $work | Out-Null
$unaligned = Join-Path $work "unaligned.apk"
$aligned   = Join-Path $work "aligned.apk"

$src = [IO.Compression.ZipFile]::OpenRead($ApkPath)
$fs  = [IO.File]::Open($unaligned, [IO.FileMode]::Create)
$dst = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($e in $src.Entries) {
        if ($e.FullName -like "META-INF/*") { continue }   # drop old signatures, we re-sign
        if ($e.FullName -eq "resources.arsc") {
            $level = [IO.Compression.CompressionLevel]::NoCompression   # must stay stored
        } else {
            $level = [IO.Compression.CompressionLevel]::Optimal
        }
        $ne = $dst.CreateEntry($e.FullName, $level)
        $out = $ne.Open()
        if ($e.FullName -eq "AndroidManifest.xml") {
            $out.Write($manifestBytes, 0, $manifestBytes.Length)
        } else {
            $in = $e.Open()
            $in.CopyTo($out)
            $in.Close()
        }
        $out.Close()
    }
} finally {
    $dst.Dispose(); $fs.Close(); $src.Dispose()
}
Write-Host ("[slim] repacked: {0:N2} MB" -f ((Get-Item $unaligned).Length / 1MB))

# ---------------------------------------------------------------- 3. zipalign + sign
if ([string]::IsNullOrEmpty($env:JAVA_HOME) -or -not (Test-Path $env:JAVA_HOME)) {
    $env:JAVA_HOME = $JavaHome
    $env:Path = "$JavaHome\bin;$env:Path"
}
& $Zipalign -f 4 $unaligned $aligned | Out-Null
if ($LASTEXITCODE -ne 0) { throw "zipalign failed (exit $LASTEXITCODE)" }

& $Apksigner sign --ks $Keystore --ks-key-alias $KeyAlias `
    --ks-pass "pass:$StorePass" --key-pass "pass:$StorePass" `
    --out $OutApk $aligned
if ($LASTEXITCODE -ne 0) { throw "apksigner sign failed (exit $LASTEXITCODE)" }

& $Apksigner verify --print-certs $OutApk | Select-Object -First 4

# ---------------------------------------------------------------- 4. report
$newSize = (Get-Item $OutApk).Length
$z = [IO.Compression.ZipFile]::OpenRead($OutApk)
foreach ($e in ($z.Entries | Where-Object { $_.FullName -match '\.so$' })) {
    $ratio = if ($e.Length -gt 0) { [math]::Round(100 * $e.CompressedLength / $e.Length, 1) } else { 100 }
    Write-Host ("  .so {0,-32} {1,10:N0} -> {2,10:N0} ({3}%)" -f $e.FullName, $e.Length, $e.CompressedLength, $ratio)
}
$z.Dispose()

Write-Host ("[slim] DONE  {0:N2} MB -> {1:N2} MB (saved {2:N2} MB)" -f ($origSize / 1MB), ($newSize / 1MB), (($origSize - $newSize) / 1MB)) -ForegroundColor Green
Write-Host "[slim] output: $OutApk"
Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
