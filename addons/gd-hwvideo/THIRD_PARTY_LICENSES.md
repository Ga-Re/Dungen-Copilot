# Third-Party Licenses

This addon redistributes binaries from the following projects.

## FFmpeg

- Project: https://ffmpeg.org
- Components used: `libavformat`, `libavcodec`, `libavutil`, `libswscale`, `libswresample`
- License of the bundled build: **LGPL-2.1-or-later**
  (configured **without** `--enable-gpl`; a minimal decode-only build)

The FFmpeg shared libraries are bundled, unmodified, in
`addons/gd-hwvideo/bin/<platform>/`, and are dynamically linked.

### Your obligations when redistributing (LGPL)

LGPL is compatible with MIT/closed-source applications. When you ship a project
that includes this addon, you must:

1. Keep FFmpeg as a **separate, dynamically-linked** library that the user can
   replace with a compatible version (this addon already ships it that way, as
   loose `.dylib`/`.so`/`.dll` files next to the extension).
2. Include FFmpeg's license notice (this file satisfies that).
3. Not strip or statically inline the FFmpeg libraries.

You do **not** need to open-source your game. If you instead build FFmpeg with
`--enable-gpl` (e.g. to add x264/x265 encoders), the combined work becomes GPL
and heavier obligations apply — but the default build shipped here is LGPL and
decode-only.

### Bundled decoders

The build enables only decoders/demuxers (h264, hevc, vp8/9, av1, mpeg4/2,
theora, aac, mp3, vorbis, opus, flac, pcm) plus `libdav1d` for AV1. No GPL-only
encoders or filters are included.

## Godot / godot-cpp

- Project: https://github.com/godotengine/godot-cpp
- License: MIT

The `godot-cpp` bindings are statically linked into the extension binary.

## dav1d (optional, if built in)

- Project: https://code.videolan.org/videolan/dav1d
- License: BSD-2-Clause
