# gd-hwvideo

Hardware-accelerated video playback for **Godot 4.5+** via FFmpeg.

Decodes H.264, HEVC, VP9, AV1, ProRes and more, with hardware acceleration
(VideoToolbox on macOS, VAAPI on Linux/x86) and automatic software fallback.
It plugs into Godot's standard `VideoStreamPlayer`.

## Install

1. Copy the `addons/gd-hwvideo/` folder into your project (or install from the
   Godot Asset Library).
2. Open the project. The GDExtension loads automatically.
3. (Optional) Enable **gd-hwvideo** under *Project Settings → Plugins*.

> The native libraries (the extension plus the bundled FFmpeg libraries) live in
> `addons/gd-hwvideo/bin/<platform>/`. They are self-contained — no system
> FFmpeg install is required.

## Usage

```gdscript
var stream := HwVideoStream.new()
stream.file = "res://video.mp4"
stream.loop = true

$VideoStreamPlayer.stream = stream
$VideoStreamPlayer.play()
```

### Metadata (no playback required)

```gdscript
var s := HwVideoStream.new()
s.file = "res://clip.mov"
print(s.get_resolution())        # Vector2i(1920, 1080)
print(s.get_duration())          # seconds
print(s.get_codec_name())        # "h264"
print(s.get_available_backends())# ["software", "videotoolbox"]
```

## Supported platforms

| Platform | Status |
|----------|--------|
| macOS arm64 (Apple Silicon) | ✅ |
| Linux x86_64 | ✅ |
| Linux arm64 (incl. Raspberry Pi*) | ✅ |
| Windows x86_64 | ✅ (software decode) |

\* Raspberry Pi decodes in software (no VAAPI); a V4L2 M2M backend is planned.

## License

This addon is **MIT-licensed** — see [LICENSE](LICENSE). It bundles FFmpeg
(**LGPL-2.1+**, decode-only, dynamically linked), which is compatible with
MIT/closed-source projects. See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)
for attribution and the (light) LGPL redistribution notes.

Project home: https://codeberg.org/gllm/gd-hwvideo
