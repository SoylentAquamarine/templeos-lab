# Write a TempleOS image to the USB stick and verify it, then boot it in the
# local VirtualBox VM TempleUSB. Run elevated:
#   powershell -ExecutionPolicy Bypass -File tools\write-stick.ps1 -Image C:\path\templeos-abc123.raw
# Refuses any disk that is not the 231 GB "USB Flash Disk".
param(
  [Parameter(Mandatory)] [string]$Image,
  [int]$Disk = 1,
  [long]$ExpectSize = 248145510400
)
$ErrorActionPreference = 'Stop'
$log = [IO.Path]::ChangeExtension($Image, '.write.log')
Start-Transcript -Path $log -Force | Out-Null
$vb = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
try {
  $d = Get-Disk -Number $Disk
  if ($d.BusType -ne 'USB' -or $d.FriendlyName -notlike '*USB Flash Disk*' -or $d.Size -ne $ExpectSize -or $d.IsBoot -or $d.IsSystem) {
    throw "Disk $Disk is not the USB stick: $($d.FriendlyName) $($d.BusType) $($d.Size)"
  }
  if (Test-Path $vb) { cmd /c "`"$vb`" controlvm TempleUSB poweroff >nul 2>&1"; Start-Sleep 4 }
  Clear-Disk -Number $Disk -RemoveData -RemoveOEM -Confirm:$false
  Update-HostStorageCache
  $len = (Get-Item $Image).Length
  $src = [IO.File]::OpenRead($Image)
  $fs = New-Object IO.FileStream("\\.\PhysicalDrive$Disk", [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite)
  $chunk = 4MB; $buf = New-Object byte[] $chunk
  # Everything after the first 1 MiB, then the first 1 MiB, so the MBR lands last.
  for ($off = [long]1MB; $off -lt $len; $off += $chunk) {
    $n = [int][Math]::Min([long]$chunk, [long]($len - $off))
    $src.Position = $off; $r = 0; while ($r -lt $n) { $r += $src.Read($buf, $r, $n - $r) }
    $fs.Position = $off; $fs.Write($buf, 0, $n)
  }
  $src.Position = 0; $r = 0; while ($r -lt 1MB) { $r += $src.Read($buf, $r, 1MB - $r) }
  $fs.Position = 0; $fs.Write($buf, 0, 1MB); $fs.Flush(); $src.Close()
  $sha = [Security.Cryptography.SHA256]::Create(); $fs.Position = 0
  for ($off = [long]0; $off -lt $len; $off += $chunk) {
    $n = [int][Math]::Min([long]$chunk, [long]($len - $off))
    $r = 0; while ($r -lt $n) { $r += $fs.Read($buf, $r, $n - $r) }
    [void]$sha.TransformBlock($buf, 0, $n, $null, 0)
  }
  [void]$sha.TransformFinalBlock((New-Object byte[] 0), 0, 0); $fs.Close()
  $got = ($sha.Hash | ForEach-Object { $_.ToString('x2') }) -join ''
  $want = (Get-FileHash $Image -Algorithm SHA256).Hash.ToLower()
  if ($got -ne $want) { throw "Readback mismatch $got vs $want" }
  Write-Output "VERIFIED $got"
  if (Test-Path $vb) {
    cmd /c "`"$vb`" startvm TempleUSB --type gui >nul 2>&1"; Start-Sleep 8
    cmd /c "`"$vb`" controlvm TempleUSB keyboardputstring 1 >nul 2>&1"
  }
  Write-Output DONE
} catch { Write-Output "ERROR: $_" } finally { Stop-Transcript | Out-Null }
