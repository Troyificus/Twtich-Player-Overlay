# Reads "now playing" info from Windows (the same info shown in the volume popup)
# and prints one JSON line whenever it changes. Works with Spotify, browsers
# (YouTube, Bandcamp, SoundCloud), Windows Media Player and most modern players.
#
# The title, artist and album are read here in PowerShell. The ALBUM ART is not:
# it is read by a small C# helper this script compiles on first run. See
# Initialize-ArtReader below for why, because the PowerShell version of that
# read looks correct and silently returns nothing.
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

# The album art reader, in C#.
#
# WHY. Reading the thumbnail in PowerShell cannot be made to work on this
# version of Windows PowerShell. `$props.Thumbnail` is projected properly,
# but `OpenReadAsync()` hands back a bare System.__ComObject instead of a
# projected IRandomAccessStreamWithContentType, and then nothing can get the
# bytes out of it. Measured, all five failing the same way:
#
#   AsStreamForRead($stream)         -> "Cannot find an overload ... count 1"
#   DataReader($stream.GetInputStreamAt(0))
#                                    -> "__ComObject does not contain a method
#                                        named GetInputStreamAt"
#   DataReader($stream)              -> cannot convert __ComObject to IInputStream
#   Await ... ([IRandomAccessStream])-> cannot convert the IAsyncOperation
#   [IRandomAccessStreamWithContentType]$stream
#                                    -> cannot convert __ComObject to it
#
# This affected every source, not one player, so the overlay has never shown
# album art for anything. The same read from compiled C#, where the WinRT
# projection genuinely applies, works first time.
#
# Everything this needs ships with Windows. The metadata is the OS's own
# System32\WinMetadata, not an SDK, and the compiler is the .NET Framework
# csc that is present on every Windows 10 and 11 install. Nothing is
# downloaded and nothing new has to be installed.
#
# The C# lives in this file on purpose rather than beside it: build/build.sh
# copies a fixed list of files into the packaged app, so a separate source
# file could be left out of a release and quietly take album art with it.
$artReaderSource = @'
using System;
using System.Threading;
using Windows.Foundation;
using Windows.Media.Control;
using Windows.Storage.Streams;

namespace NowPlayingOverlay
{
    public static class MediaArt
    {
        // No async/await: that pulls in the await machinery for no gain, when
        // a blocking read on a worker thread is all this needs.
        static T Wait<T>(IAsyncOperation<T> operation, int timeoutMs, string what)
        {
            int waited = 0;

            while (operation.Status == AsyncStatus.Started && waited < timeoutMs)
            {
                Thread.Sleep(10);
                waited += 10;
            }

            if (operation.Status == AsyncStatus.Completed)
                return operation.GetResults();

            AsyncStatus status = operation.Status;

            try { operation.Cancel(); } catch { }

            if (status == AsyncStatus.Started)
                throw new TimeoutException(what + " did not finish within " + timeoutMs + "ms");

            throw new InvalidOperationException(what + " failed: status " + status
                                                 + ", error 0x" + operation.ErrorCode.HResult.ToString("x8"));
        }

        static string ReadOnThisThread(string appUserModelId, int maxBytes)
        {
            var manager = Wait(GlobalSystemMediaTransportControlsSessionManager.RequestAsync(),
                                5000, "requesting the session manager");

            GlobalSystemMediaTransportControlsSession chosen = null;

            foreach (var session in manager.GetSessions())
            {
                if (!string.Equals(session.SourceAppUserModelId, appUserModelId,
                                    StringComparison.OrdinalIgnoreCase))
                    continue;

                chosen = session;

                // One app can own more than one session. Prefer the playing
                // one, which is the one the caller picked.
                if (session.GetPlaybackInfo().PlaybackStatus
                     == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing)
                    break;
            }

            if (chosen == null)
                return "";

            var properties = Wait(chosen.TryGetMediaPropertiesAsync(), 5000, "reading media properties");
            var thumbnail = properties.Thumbnail;

            if (thumbnail == null)
                return "";

            using (var stream = Wait(thumbnail.OpenReadAsync(), 5000, "opening the thumbnail"))
            {
                if (stream.Size == 0 || stream.Size > (ulong) maxBytes)
                    return "";

                uint size = (uint) stream.Size;
                var reader = new DataReader(stream.GetInputStreamAt(0));
                Wait(reader.LoadAsync(size), 5000, "loading the thumbnail");

                var bytes = new byte[size];
                reader.ReadBytes(bytes);

                string contentType = stream.ContentType;

                if (string.IsNullOrEmpty(contentType))
                    contentType = "image/png";

                return "data:" + contentType + ";base64," + Convert.ToBase64String(bytes);
            }
        }

        // "" means no art, which is normal rather than an error: plenty of
        // tracks have none.
        //
        // The read happens on an MTA thread rather than the caller's. A WinRT
        // async call made from a single-threaded apartment needs that
        // apartment pumped before it can complete, and a script waiting on
        // the result is not pumping anything, so every call timed out until
        // this was moved off the calling thread.
        public static string ReadDataUri(string appUserModelId, int maxBytes)
        {
            string result = "";
            Exception failure = null;

            Thread worker = new Thread(delegate()
            {
                try { result = ReadOnThisThread(appUserModelId, maxBytes); }
                catch (Exception e) { failure = e; }
            });

            worker.IsBackground = true;
            worker.SetApartmentState(ApartmentState.MTA);
            worker.Start();

            if (!worker.Join(20000))
                throw new TimeoutException("the album art read did not finish within 20s");

            if (failure != null)
                throw failure;

            return result;
        }
    }
}
'@

$artReaderReady = $false

function Initialize-ArtReader {
  # Compiled next to this script, which main.js has already placed in the
  # app's own writable user-data folder. Cached: the name carries a hash of
  # the source above, so an updated script builds a new one and an existing
  # install does not recompile on every launch.
  $folder = if ($PSScriptRoot) { $PSScriptRoot } else { $env:TEMP }

  $hash = [BitConverter]::ToString(
    [Security.Cryptography.SHA1]::Create().ComputeHash(
      [Text.Encoding]::UTF8.GetBytes($artReaderSource))).Replace('-', '').Substring(0, 12)

  $dll = Join-Path $folder "media-art-$hash.dll"

  if (Test-Path $dll) {
    Add-Type -Path $dll
    return $true
  }

  $clr = [System.Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()
  $csc = Join-Path $clr 'csc.exe'
  $winmd = Join-Path $env:WINDIR 'System32\WinMetadata'

  if (-not (Test-Path $csc)) { throw "no C# compiler at $csc" }
  if (-not (Test-Path $winmd)) { throw "no Windows metadata at $winmd" }

  $source = Join-Path $folder "media-art-$hash.cs"
  Set-Content -Path $source -Value $artReaderSource -Encoding UTF8

  # Deliberately NOT Add-Type -ReferencedAssemblies: that tries to LOAD each
  # reference, and a .winmd is metadata rather than a loadable assembly, so
  # it fails with "the given assembly name or codebase was invalid". csc
  # takes them happily.
  $output = & $csc @(
    '/nologo', '/target:library', '/optimize+',
    "/out:$dll",
    "/reference:$(Join-Path $clr 'System.Runtime.dll')",
    "/reference:$winmd\Windows.Foundation.winmd",
    "/reference:$winmd\Windows.Media.winmd",
    "/reference:$winmd\Windows.Storage.winmd",
    $source
  )

  Remove-Item $source -ErrorAction SilentlyContinue

  if (-not (Test-Path $dll)) {
    # The first diagnostic only, trimmed. This ends up on one line in the
    # app's status panel, and the whole of csc's output there is a wall of
    # text nobody can read.
    $detail = "$(@($output | Where-Object { $_ -match 'error' })[0])"
    if (-not $detail) { $detail = "$(@($output)[0])" }
    if ($detail.Length -gt 160) { $detail = $detail.Substring(0, 160) + '...' }
    throw "compiling the album art reader failed. $detail"
  }

  Add-Type -Path $dll
  return $true
}

try {
  $artReaderReady = Initialize-ArtReader
} catch {
  # Art is the only thing lost. Everything else still works, so this reports
  # and carries on rather than exiting.
  #
  # Its own message type rather than 'warn': this one is permanent for the
  # life of the process and worth showing the user, while 'warn' below is for
  # transient hiccups that fix themselves on the next poll.
  Out-Json @{ type = 'artwarn'; message = "$($_.Exception.Message)" }
}

Out-Json @{ type = 'ready' }

function Get-Art($props, $app) {
  try {
    # Cheap precondition, and the one part of the thumbnail that PowerShell
    # CAN read: no reference means no art, so there is nothing to call for.
    if (-not $props.Thumbnail) { return '' }
    if (-not $artReaderReady) { return '' }
    return [NowPlayingOverlay.MediaArt]::ReadDataUri($app, 3MB)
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
        $art = Get-Art $p $app
        if (-not $art) { Start-Sleep -Milliseconds 600; $p = Await ($chosen.TryGetMediaPropertiesAsync()) $propType; $art = Get-Art $p $app }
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
