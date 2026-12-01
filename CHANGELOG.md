# Changelog

Every release of Now Playing Overlay, newest first.

**Only the current release stays on the [releases page](https://github.com/Troyificus/Twtich-Player-Overlay/releases).** Deleting
a release destroys its notes along with its download, so the notes go in
here, and are pushed, *before* anything is removed. Download links and
checksums are left out, because those files stop existing.

Git tags are kept. They map a version to the commit it was built from and
they live on their own tab, so they cost nothing on the releases page.

A release's notes are written in `build/release-notes.md`, which the build
workflow uses as the release body, and that file holds only the newest
release. Copy them in here as part of publishing.

## 1.0.2

*1 December 2026*

### Album art works

Album art now appears, for every player Windows reports it for: Spotify,
YouTube and other browser tabs, VLC, and the rest.

It had never worked, for any source. Windows was asked for the cover
correctly and handed it over correctly, but the part of the app that read
it could not get the bytes out: PowerShell could see that a cover existed
and then failed, silently, every way there was of reading it. The art is
now read by a small helper the app compiles the first time it runs, using
parts of Windows that are already on the PC. Nothing is downloaded and
nothing needs installing.

If that ever fails on a particular machine, the Status panel says why, and
everything apart from the art carries on working.

Everything else is unchanged from 1.0.1.

## 1.0.1

*24 October 2026*

First release, for Windows 10 and 11.

- Album art, song, artist and album from Spotify, YouTube, Bandcamp, VLC
  and most other players
- Spectrum visualiser bars
- Live settings for position, size, colours, font and bars
- Level meter, and a choice of audio source if the bars stay still

_The album art in that list never actually worked. It was fixed in 1.0.2._
