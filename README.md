<p align="center"><img src="docs/icon.png" width="96" alt=""></p>

<h1 align="center">LilacAnime iOS</h1>

<p align="center">
  <a href="https://github.com/wnsdn-dev/LilacAnime-ios/releases/latest"><img src="https://img.shields.io/github/v/release/wnsdn-dev/LilacAnime-ios?label=%EC%B5%9C%EC%8B%A0%20%EB%B2%84%EC%A0%84&color=b98fd6" alt="최신 버전"></a>
  <a href="https://github.com/wnsdn-dev/LilacAnime-ios/actions/workflows/kmp.yml"><img src="https://img.shields.io/github/actions/workflow/status/wnsdn-dev/LilacAnime-ios/kmp.yml?branch=main&event=workflow_dispatch&label=iOS%20%EB%B9%8C%EB%93%9C" alt="iOS 빌드와 테스트 상태"></a>
  <img src="https://img.shields.io/badge/iOS-16%2B-555555?logo=apple" alt="iOS 16 이상">
  <img src="https://img.shields.io/badge/iPhone%20%C2%B7%20iPad-SideStore-555555" alt="iPhone · iPad, SideStore">
</p>

<p align="center">
  <a href="https://github.com/wnsdn-dev/LilacAnime-ios/releases/latest/download/LilacAnime-SideStore.ipa"><img src="https://img.shields.io/badge/%EB%B0%9B%EA%B8%B0-iPhone%20%C2%B7%20iPad%20IPA-c8a2c8" alt="IPA 받기"></a>
  <a href="https://github.com/whispelyn-byte/LilacAnime-desktop"><img src="https://img.shields.io/badge/Windows%20%C2%B7%20macOS-%EB%8D%B0%EC%8A%A4%ED%81%AC%ED%83%91%20%EB%B2%84%EC%A0%84-c8a2c8" alt="데스크탑 버전"></a>
</p>

<p align="center">
  <a href="https://github.com/dream150/LilacAnime">LilacAnime</a> Android 앱과 <a href="https://github.com/whispelyn-byte/LilacAnime-desktop">데스크탑 앱</a>을 iPhone · iPad로 옮긴 앱입니다.<br>
  여러 사이트의 애니를 한 화면에서 찾아 보고, 한국어 자막을 자동으로 찾아 입히고,<br>
  없으면 일본어·영어 자막을 한국어로 번역해 줍니다. 회차를 내려받아 오프라인에서도 볼 수 있습니다.
</p>

| <img src="docs/screenshots/home-dark.png" width="240" alt="홈"> | <img src="docs/screenshots/detail-dark.png" width="240" alt="작품 화면"> |
|---|---|

## 주요 기능

- **한 번에 검색**: RE:Anime · Miruro · Animenosub · 애니24 · 링크애니를 한국어 제목으로 함께 찾고, 시즌은 카드 하나로 묶어 보여 줍니다.
- **한국어 자막**: 여러 사이트와 블로그에서 자동으로 찾고, 없으면 AI로 번역합니다. 싱크도 자동으로 맞춥니다.
- **보기**: 이어보기, OP/ED 건너뛰기, 다음 화 자동 재생, PiP, AirPlay · Chromecast, 다운로드.
- **노래**: 오프닝 · 엔딩 듣기, 움직이는 가사, 저장과 플레이리스트.
- **놀이터**: 애니 뽑기, OP 맞히기, 덕력과 업적, 올해의 결산.
- **동기화**: 내 서버로 [데스크탑 앱](https://github.com/whispelyn-byte/LilacAnime-desktop)과 내 목록 · 시청 기록을 맞춥니다.

## 설치

iOS 16 이상, App Store 앱이 아니라서 [SideStore](https://docs.sidestore.io/docs/installation/prerequisites)로 설치합니다.

1. **[IPA 받기](https://github.com/wnsdn-dev/LilacAnime-ios/releases/latest/download/LilacAnime-SideStore.ipa)**
2. SideStore의 **My Apps → +**에서 받은 IPA를 고릅니다.
3. 업데이트를 받으려면 SideStore나 LiveContainer의 **Sources**에 아래 주소를 추가합니다.

~~~text
https://github.com/wnsdn-dev/LilacAnime-ios/releases/latest/download/source.json
~~~

업데이트할 때 **기존 앱을 지우지 마세요.** 지우면 시청 기록과 다운로드가 함께 지워집니다. Apple Silicon Mac용 ZIP은 [릴리즈](https://github.com/wnsdn-dev/LilacAnime-ios/releases/latest)에 있습니다.

## 더 보기

- [사용 안내](docs/guide.md): 자막 · 번역 설정, TMDB 키, 동기화, 문제 해결, 개발
- [바뀐 점](https://github.com/wnsdn-dev/LilacAnime-ios/releases)
- [영상 사이트 주소](servers.json): 사이트가 주소를 옮기면 이 파일만 고칩니다. 앱이 읽어 갑니다.

## 크레딧

- 원본 Android 앱: [dream150/LilacAnime](https://github.com/dream150/LilacAnime)
- 데스크탑 앱: [whispelyn-byte/LilacAnime-desktop](https://github.com/whispelyn-byte/LilacAnime-desktop)
- 재생: [mpv](https://github.com/mpv-player/mpv) · [MPVKit](https://github.com/mpvkit/MPVKit)
- 자막: Kairan · Csora · Anissia · [Jimaku](https://jimaku.cc)
- 음성 인식: [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) ([MIT 라이선스](iosApp/LilacAnime/Resources/WhisperKit-LICENSE.txt))
- 로컬 AI: [llama.cpp](https://github.com/ggml-org/llama.cpp) · [nlohmann/json](https://github.com/nlohmann/json)
- 압축 자막: [libarchive](https://github.com/libarchive/libarchive)
- OP/ED 구간: [AniSkip](https://aniskip.com)
- 한국어 제목: [TMDB](https://www.themoviedb.org) · [AniList](https://anilist.co) · [Wikidata](https://www.wikidata.org). This product uses the TMDB API but is not endorsed or certified by TMDB.

원본과 각 의존성의 라이선스 조건을 따릅니다.
