# Reads "now playing" info from Windows (the same info shown in the volume popup)
# and prints one JSON line whenever it changes. Works with Spotify, browsers
# (YouTube, Bandcamp, SoundCloud), Windows Media Player and most modern players.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Out-Json($obj) { [Console]::Out.WriteLine(($obj | ConvertTo-Json -Compress)); [Console]::Out.Flush() }

try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
  })[0]
  function Await($op, [Type]$type) {
    $task = $asTaskGeneric.MakeGenericMethod($type).Invoke($null, @($op))
    $null = $task.Wait(5000)
    if (-not $task.IsCompleted) { throw 'timed out' }
    $task.Result
  }
  $null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
  $null = [Windows.Storage.Streams.IRandomAccessStreamWithContentType, Windows.Storage.Streams, ContentType = WindowsRuntime]
  $null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
  $mgrType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]
  $propType = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties]
  $mgr = Await ($mgrType::RequestAsync()) $mgrType
} catch {
  Out-Json @{ type = 'error'; message = "$($_.Exception.Message)" }
  exit 1
}
Out-Json @{ type = 'ready' }

function Read-Bytes($s) {
  try {
    $net = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($s)
    $ms = New-Object System.IO.MemoryStream
    $net.CopyTo($ms)
    return ,($ms.ToArray())
  } catch {}
  # fallback for systems where the stream helper will not bind
  $size = [uint32]$s.Size
  $reader = New-Object Windows.Storage.Streams.DataReader($s.GetInputStreamAt(0))
  $null = Await ($reader.LoadAsync($size)) ([uint32])
  $bytes = New-Object byte[] $size
  $reader.ReadBytes($bytes)
  return ,$bytes
}

function Get-Art($props) {
  try {
    if (-not $props.Thumbnail) { return '' }
    $s = Await ($props.Thumbnail.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
    $ct = $s.ContentType; if (-not $ct) { $ct = 'image/png' }
    $bytes = Read-Bytes $s
    if ($bytes.Length -eq 0 -or $bytes.Length -gt 3MB) { return '' }
    return "data:$ct;base64," + [Convert]::ToBase64String($bytes)
  } catch { return '' }
}

$lastKey = $null
$lastArtKey = $null
$art = ''
while ($true) {
  try {
    $chosen = $null; $chosenStatus = 'Stopped'
    foreach ($s in $mgr.GetSessions()) {
      $st = $s.GetPlaybackInfo().PlaybackStatus.ToString()
      if ($st -eq 'Playing') { $chosen = $s; $chosenStatus = $st; break }
    }
    if (-not $chosen) {
      $chosen = $mgr.GetCurrentSession()
      if ($chosen) { $chosenStatus = $chosen.GetPlaybackInfo().PlaybackStatus.ToString() }
    }

    if ($chosen) {
      $p = Await ($chosen.TryGetMediaPropertiesAsync()) $propType
      $title = [string]$p.Title; $artist = [string]$p.Artist; $album = [string]$p.AlbumTitle
      if (-not $artist) { $artist = [string]$p.AlbumArtist }
      $app = [string]$chosen.SourceAppUserModelId
      $artKey = "$app|$title|$artist|$album"
      if ($artKey -ne $lastArtKey) {
        # thumbnails sometimes arrive a moment after the title, so retry once
        $art = Get-Art $p
        if (-not $art) { Start-Sleep -Milliseconds 600; $p = Await ($chosen.TryGetMediaPropertiesAsync()) $propType; $art = Get-Art $p }
        $lastArtKey = $artKey
      }
      $key = "$artKey|$chosenStatus|$($art.Length)"
      if ($key -ne $lastKey) {
        Out-Json @{ type = 'track'; status = $chosenStatus; title = $title; artist = $artist; album = $album; app = $app; art = $art }
        $lastKey = $key
      }
    } elseif ($lastKey -ne 'none') {
      Out-Json @{ type = 'track'; status = 'Stopped'; title = ''; artist = ''; album = ''; app = ''; art = '' }
      $lastKey = 'none'; $lastArtKey = $null
    }
  } catch {
    Out-Json @{ type = 'warn'; message = "$($_.Exception.Message)" }
    Start-Sleep -Seconds 2
  }
  Start-Sleep -Milliseconds 700
}
