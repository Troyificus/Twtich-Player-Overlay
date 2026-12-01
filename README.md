# Now Playing Overlay

A "now playing" panel for Twitch streams, for Streamlabs and OBS on Windows. It shows the album art, song, artist and album of whatever is playing on your PC, with a spectrum visualiser that moves with the music.

![Now playing panel](docs/preview.png)

It doesn't play music itself. It listens to whatever is playing on your PC, so it works with **Spotify, YouTube, Bandcamp, SoundCloud, VLC, Windows Media Player** and any other player that shows up in the Windows volume popup.

## Download

**[Download the latest version (Windows 10 and 11)](https://github.com/Troyificus/twtich-player-overlay/releases/latest/download/NowPlayingOverlay.zip)**

Only the current version stays on the [Releases page](https://github.com/Troyificus/twtich-player-overlay/releases). What changed in each one is in the [changelog](CHANGELOG.md).

## Getting started

1. Unzip the download anywhere, for example in Documents. Keep all the files together.
2. Double click **Now Playing Overlay.exe**.
   The first time you run it, Windows may say it protected your PC, because the app isn't from the Microsoft Store. Click **More info**, then **Run anyway**.
3. In the app window, click **Copy link**.
4. In Streamlabs or OBS, add a **Browser Source** to your scene with:
   - URL: the link you copied (`http://127.0.0.1:8765/overlay`)
   - Width: `1920`
   - Height: `1080`
5. Put the Browser Source above your background.

Keep the app open while you stream; closing its window stops the overlay. Your music still reaches the stream the normal way, through Desktop Audio.

## Customising

The app window lets you change the corner, size, colours, font, which details are shown, and the style of the bars. Changes appear on your stream straight away and are saved automatically.

## Good to know

- The bars react to **all sound on the PC**, including games and Discord. To make them follow only your music, see *Bars do not move* below.
- Song info comes from Windows' media controls. Spotify, Chrome, Edge, Firefox, Windows Media Player, MusicBee and AIMP all work out of the box.
- **VLC** needs the free [vlc-win10smtc](https://github.com/spmn/vlc-win10smtc) plugin. Copy `libwin10smtc_plugin.dll` into `VLC\plugins\misc`, then in VLC go to Tools > Preferences > Show settings: All > Interface > Control interfaces, tick **Windows SMTC integration**, and click Save.
- YouTube videos usually have no album, and the "artist" is the channel name. The **Split "Artist - Song" titles** option tidies titles such as "Artist - Song (Official Video)" into separate lines.
- If two players are running, the one that's playing wins.
- **Album art** is read by a tiny helper the app compiles the first time it runs, using components that are already part of Windows. Nothing is downloaded and nothing needs installing. If that ever fails, the Status panel says so and everything except the art keeps working.

## Troubleshooting

**Bars do not move**
Play some music and watch the level meter under **Sound for the bars**. If it stays at zero, change **Listen to**:
- **Stereo Mix** works on many PCs. To turn it on, open Windows Sound settings > More sound settings > Recording, right click Stereo Mix and choose Enable.
- A free virtual cable such as [VB-Audio Virtual Cable](https://vb-audio.com/Cable/) also works. Set your music player's output to the cable and pick **CABLE Output** in the app. The bars then follow only your music.

**No song name**
Press a volume key and check whether the song appears in the Windows volume popup. If it doesn't appear there, the player doesn't report songs to Windows.

**"Port 8765 is already in use"**
The app is probably already open. Check the taskbar or Task Manager.

**Browser Source is blank**
Make sure the app is running, then right click the source in Streamlabs and choose Refresh.

## Advanced

- Settings are stored in `%APPDATA%\Now Playing Overlay\settings.json`.
- To restyle the overlay completely, create a folder called `overlay` next to the exe and put your own copy of `overlay.html` in it (start from `resources\app\public\overlay.html`). The app uses your copy instead of the built-in one.
- To uninstall, delete the app folder and the settings folder above.

## How it works (for developers)

It's an Electron app:

- `capture.html` captures system audio through Windows loopback (or a chosen input device) and turns it into 64 frequency bands.
- `media.ps1` reads Windows' System Media Transport Controls for the title, artist and album. The album art is read by a small C# helper embedded in that script, which it compiles on first run into the app's user-data folder: PowerShell can see the thumbnail but cannot get the bytes out of it (the reasons are listed in the script).
- `server.js` serves the overlay and settings pages on `127.0.0.1:8765` and streams live data over WebSocket.
- `public/overlay.html` is the Browser Source page; `public/settings.html` is the control panel.

To try the pages without Windows, run `npm install` and then `node server.js --demo`, and open `http://127.0.0.1:8765/settings`.

To build the app, put the files from this repository (plus `node_modules/ws`) into the `resources/app` folder of an [Electron 33](https://github.com/electron/electron/releases/tag/v33.2.1) Windows x64 download, delete `resources/default_app.asar`, and rename `electron.exe`.
