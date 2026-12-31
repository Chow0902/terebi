# Terebi Android (Flutter + Liquid Glass)

Unofficial Bilibili Android client ported from the SwiftUI [Terebi](https://github.com/Chow0902/terebi) repository using **Flutter** and **`liquid_glass_widgets`** (custom Impeller fragment shaders for refractive blur, specular rims, liquid morphing tabs, sheets, dialogs, and controls).

## Features
- **Liquid Glass UI (`liquid_glass_widgets ^1.35.0`)**: Floating `GlassTabBar.searchable` (首页 / 动态 / 我的 + Search orb), `GlassAppBar`, `GlassModalSheet`, `GlassDialog`, `GlassGroupedSection`, `GlassSwitch`, `GlassSlider`, `GlassSegmentedControl`, `GlassPullDownButton`, and 8 light/dark theme presets (matching SwiftUI `AppTheme`).
- **Discovery & Search**: Web recommend feed (with dislike + undo), Popular, Ranking, Live room list by area + following live strip, Bangumi/PGC index & weekly timeline & detail view, multi-scope search (video/user/bangumi/film/live) with hot search, recent history, live suggestions, and `BV`/`av`/`ss`/`ep`/`live`/`uid`/`b23.tv` direct link resolver.
- **Video Player & Danmaku**: `media_kit` (`libmpv`) DASH playback (separate video + audio streams with Bilibili headers) + `durl` progressive fallback, quality & CDN selector, playback speed, gesture controls (double-tap ±10s, long-press 2×, drag brightness/volume/seek), fullscreen landscape Liquid Glass pill controls, pure-Dart protobuf `seg.so` danmaku parser + lane collision renderer, CC subtitles, chapters, AI summary, high-energy curve, optional SponsorBlock segments, playback queue, and end-of-playback modes.
- **Live Streaming**: HLS line & quality switching, WebSocket live danmaku (`op=7/2/5`, zlib decompression), super chats, chat history, danmaku sending, and like.
- **Social & Account**: QR code login (`passport.bilibili.com`), WBI request signing, `buvid3`/`b_nut`/`buvid4` bootstrap, Dynamics feed (video/article/repost/images, like, publish, forward, delete), Opus/Article reader, comments & sub-replies (like/dislike/reply/delete), user space profile, watch history (local & cloud), favorites (create/edit/delete), watch later, following/followers, notifications & private messages, blocklist & danmaku filter words, and full settings.

## CI/CD APK Build
GitHub Actions workflow `.github/workflows/build_apk.yml` automatically scaffolds Flutter `3.47.9` Android Gradle files, applies `android_config/`, runs `flutter analyze`, builds split-per-ABI release APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`), and uploads them as workflow artifacts.

## License
GPL-3.0-only (preserved from upstream Terebi).
