NOW PLAYING OVERLAY  (version 1.0.1, Windows 10 and 11)
=====================================================

A "now playing" panel for your stream: album art, song, artist and album,
plus a spectrum visualiser that moves with the music.

It does not play music itself. It listens to whatever is playing on your PC,
so you can use Spotify, YouTube, Bandcamp, SoundCloud, local files in Windows
Media Player, or any other player that shows up in the Windows volume popup.


GETTING STARTED
---------------
1. Unzip this folder anywhere (for example Documents). Keep all the files together.
2. Double click "Now Playing Overlay.exe".
   The first time, Windows may say it protected your PC, because the app is
   not from the Microsoft Store. Click "More info", then "Run anyway".
3. The app window shows a link. Click "Copy link".
4. In Streamlabs (or OBS), add a Browser Source to your scene:
     URL:     paste the link  (http://127.0.0.1:8765/overlay)
     Width:   1920
     Height:  1080
5. Put the Browser Source above your background. Done.

Keep the app open while you stream. Closing its window stops the overlay.
Your music reaches the stream the normal way, through Desktop Audio.


CHANGING THE LOOK
-----------------
Use the app window: corner, size, colours, font, what to show, and the bars.
Changes appear on your stream straight away and are saved automatically.


GOOD TO KNOW
------------
* The bars react to ALL sound on the PC, including games and Discord.
  On a "stream starting" screen that is usually just your music.
* Song info comes from Windows' media controls. Spotify, Chrome, Edge,
  Firefox, Windows Media Player, MusicBee and AIMP all work.
  VLC 3 and foobar2000 need a plugin to report songs to Windows.
* YouTube videos often have no album, and the "artist" is the channel name.
  The "Split Artist - Song titles" option tidies titles like
  "Artist - Song (Official Video)" into separate lines.
* If two players are running, the one that is playing wins.


TROUBLESHOOTING
---------------
Bars do not move:
  Look at "Sound for the bars" in the app while music plays. If the level
  stays at zero, change "Listen to" to another option. "Stereo Mix" works on
  many PCs: in Windows, open Sound settings, More sound settings, Recording,
  right click Stereo Mix and choose Enable. A virtual cable such as
  VB-Audio Cable also works, and lets the bars follow only your music player.

No song name:
  Check that the song appears in the Windows volume popup (press a volume
  key on the keyboard). If it does not show there, the player does not report
  songs to Windows.

"Port 8765 is already in use":
  The app is probably already open. Check the taskbar or Task Manager.

Browser Source is blank:
  Make sure the app is running, then right click the source in Streamlabs
  and choose Refresh.


ADVANCED
--------
Settings are stored in  %APPDATA%\Now Playing Overlay\settings.json
To restyle the overlay completely, create a folder called "overlay" next to
the exe and copy overlay.html into it from resources\app\public. The app uses
your copy instead of the built in one.

To uninstall, delete this folder and the settings folder above.
