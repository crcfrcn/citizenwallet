<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="언어"> <strong>한국어</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English</a><br>
<a href="../es/README.md" lang="es" hreflang="es">Español</a><br>
<a href="../fr/README.md" lang="fr" hreflang="fr">Français</a><br>
<a href="../de/README.md" lang="de" hreflang="de">Deutsch</a><br>
<a href="../it/README.md" lang="it" hreflang="it">Italiano</a><br>
<a href="../pt/README.md" lang="pt" hreflang="pt">Português</a><br>
<a href="../ru/README.md" lang="ru" hreflang="ru">Русский</a><br>
<a href="../ar/README.md" lang="ar" hreflang="ar">العربية</a><br>
<a href="../hi/README.md" lang="hi" hreflang="hi">हिन्दी</a><br>
<a href="../ja/README.md" lang="ja" hreflang="ja">日本語</a><br>
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어 ✓</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="CitizenWallet 로고"></p>

# 시티즌월렛 · CitizenWallet

**그것은 당신의 지갑이고 당신 스스로 결정을 내립니다. 먼저 서명하려는 내용을 명확하게 읽은 다음 직접 확인하십시오.**

CitizenWallet는 iOS 및 Android용 오프라인 계정 관리 및 QR 코드 서명 제품입니다. 독립 장치에 계정을 저장하고, CitizenApp, 노드 또는 기타 지원 제품의 요청을 검토하고, QR 코드에 응답하여 서명된 결과를 반환합니다.

[시작하기](#start) 사용 시작 · [QR 코드를 스캔하여 서명하세요](#signing) · [경계를 검토하세요](#review) · [개발 및 건설](#build) · [소스 코드 탐색](#source)

![오프라인 지갑 관리, 검토 및 확인을 위한 제품 경험 일러스트레이션.](../../../../icons/story.gif)

## 제품분업

![네트워크 제품은 요청을 생성하고, 오프라인 CitizenWallet 서명을 검토하며, 연결된 제품은 계속 제출 및 쿼리를 수행합니다](overview.svg)를 제출하고 쿼리합니다.

| 제품 | 책임있는 일 |
|---|---|
| CitizenApp, 노드 또는 워크벤치 | 비즈니스 시작, 검토 가능한 요청 준비, 거래 브로드캐스트 및 온체인 결과 읽기 |
| CitizenWallet | 계정 생성 및 복원, 오프라인 검토, 서명 승인, 응답 코드 제시 |
| CitizenChain 런타임 | 실제 실행 결과를 결정하기 위해 서명, 비즈니스 자격 및 온체인 규칙을 확인합니다. |

지갑 장치는 인터넷에 연결될 필요가 없습니다. 서명 승인은 특정 요청에 대한 것이며, 서명 완료 및 최종 거래 유효성은 별도로 확인됩니다.

<a id="start"></a>

## 시작하기

### 소프트웨어 받기

[공식 출시 페이지](https://github.com/crcfrcn/citizenwallet/releases)에서 해당 플랫폼의 배송 및 검증 데이터를 확인하거나, 공식 홈페이지에 오픈된 매장 채널을 이용해보세요. Android의 APK는 설치에 사용되고 AAB는 스토어 배포에 사용됩니다. iOS는 해당 매장이나 공인 테스트 채널을 통해 설치되며, IPA에는 일치하는 서명 및 배포 자격이 필요합니다.

### 나만의 계정을 준비하세요

1. 새 지갑을 생성하거나 자신만의 니모닉 문구와 필요한 복구 정보를 포함하여 가져오세요.
2. 지시에 따라 백업 확인을 완료하고 니모닉 문구와 해당 복구 데이터를 보관하세요.
3. 동일한 지갑에서 파생 계정을 관리하고 계정 유형 및 주소를 확인하세요. 지갑명, 계좌명은 최대 10자까지 가능합니다.
4. 연결된 제품에 계정 QR 코드 또는 공개 주소를 제시하세요. 개인 키와 니모닉 문구는 귀하의 서명 장치와 백업에 남아 있습니다.

다양한 서명 방법은 자체 규칙에 따라 계정을 파생합니다. 네이티브 트랜잭션에 사용되는 스테이지 규칙은 대상 체인에 의해 결정됩니다. 소프트웨어 업데이트 또는 단계 변경은 자동으로 계정을 변환하거나 잔액을 마이그레이션하지 않습니다.

<a id="signing"></a>

## 스캔을 완료하고 서명하세요.

![계정 준비, 백업 보안, 요청 스캔, 항목 검토 및 응답 코드 제출 과정](workflow.svg)

1. 온라인 상품에서 사업자 및 서명계좌를 선택하고 서명요청코드를 생성하세요.
2. CitizenWallet를 사용하여 요청을 스캔하여 현재 계정과 실제 비즈니스 의미를 확인하세요.
3. 수취인, 금액, 체인 신원, 기관, CID 또는 거버넌스 객체와 같은 관련 필드를 확인하세요.
4. 기기 승인을 통해 서명을 확인하고 서명 응답 QR 코드를 제시하세요. 승인되지 않은 요청은 취소될 수 있습니다.
5. 네트워크로 연결된 제품은 응답 코드를 다시 스캔하여 계속 제출하고, 최종 실행 결과는 원본 제품에서 확인됩니다.

만료, 인식할 수 없음, 구문 분석 충돌, 계정 불일치, 잘못된 생성 해시 또는 서명 테일, 지원되지 않는 거래 버전과 같은 요청은 거부됩니다. 민감한 데이터는 장치 보호 조건이 충족되는 경우에만 표시됩니다. 스크린샷, 화면 녹화 또는 보호 실패는 해당 표시 및 인증 프로세스에 영향을 미칩니다.

<a id="review"></a>

## 어떤 업체를 검토할 수 있나요?

| 카테고리 | 이미 장면에 연결되어 있습니다. |
|---|---|
| 신원 및 승인 | 로그인, 시민권 확인, 첫 번째 바인딩, 지원되는 바인딩 변경 및 작업 액세스 |
| 자금 운용 | 일반 이체, 개인 다중 서명, 기관 자금, 크로스체인 이체 및 이 체인 내 외부 자산 이체 |
| 지갑으로 교환하기 | 정기지불 또는 정기예금을 직접 교환할 경우 수취계좌는 서명계좌와 동일해야 합니다. |
| 공공 거버넌스 | 등록된 제안, 투표, 입법, 업그레이드 및 검증 키 등 |
| 기타 승인 | 청산복호화, 충전정보 확인, 등록된 출시 및 배포 승인 |

크로스체인 전송은 원래 발행된 자산을 이동하며 수취인은 다를 수 있습니다. 동일한 지갑에서 교환은 개인이 보유한 하나의 통화를 다른 통화로 교환하고 출력은 동일한 서명 계정으로 반환됩니다. 지갑은 요청에서 확인된 콘텐츠를 검토하고 네트워크 제품에 대한 크로스체인 작업을 생성하지 않습니다.

**녹색 서명은 등록 요청이 완전히 구문 분석되었으며 계정 및 기타 오프라인 확인이 통과되었음을 나타냅니다.** 잔액, 자금 풀, 시장 가격, 실제 가격, 온체인 등록, 최종성 및 도착은 여전히 ​​네트워크 측에서 확인해야 합니다. 데이터가 부족한 경우 생성 해시, 자산 번호 및 원본 단위가 표시되며 해당 숫자를 기반으로 통화 및 정확성이 유추되지 않습니다.

<a id="build"></a>

## 개발, 구축 및 제공

인터페이스는 Flutter/Dart를 사용하며 서명 코어는 이 웨어하우스 `signing/`의 Rust 구현 및 공유 프로토콜 배선을 통해 제공됩니다. 인터넷 앱과 독립적으로 유지 관리되고 게시됩니다.

소스 코드를 구성하려면 언어 공유, QR 코드 프로토콜, 서명 인증 및 고유한 전체 체인 규칙에 사용되는 동일한 수준의 `citizenchain/`가 필요합니다. 종속성 및 버전에 대해서는 [pubspec.yaml](../../../../pubspec.yaml), [핵심 성명서에 서명하세요](../../../../signing/Cargo.toml) 및 [도구 선언](../../../../scripts/config.mjs)를 참조하세요.

현재 선언 도구에는 Node.js `25.2.1`, Rust `1.97.1` 및 Flutter `3.47.2`가 포함됩니다. 모바일 네이티브 빌드에는 해당 Android SDK/NDK, Xcode 및 CocoaPod도 필요합니다. 특정 버전과 공식 제공 단계는 [워크플로우](../../../../.github/workflows/)의 적용을 받습니다.

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

한 번에 하나의 플랫폼을 선택하세요. 현재 네이티브 항목은 선언된 네이티브 도구 디렉터리를 읽고, 수정된 CC58 공식 버전을 확인하고, 전체 체인 사양과 Rust 서명 라이브러리를 조합하여 독립적인 프로젝트에 빌드합니다. 서명, 설치 및 생산을 위해 `TATA_COMPILE`를 출력하고 완료 후 현재 임시 사이트 라운드를 정리합니다. 호출자는 사이트가 출시되기 전에 제품 생산을 완료해야 합니다. iOS 기본 컴파일은 서명되지 않은 앱을 사용하고 공식 배포는 기존 워크플로를 사용합니다.

제품을 구축할 때 시그니처 코어, 체인 규칙, QR 코드 프로토콜 및 지갑 인터페이스가 동일한 방식으로 전달되는지 확인해야 합니다. 전체 네트워크 단말기-지갑-격리 체인에 대한 오프라인 검토 및 반납 및 장비 인수는 별도로 수행됩니다.

<a id="source"></a>

## 소스 코드 탐색

| 경로 | 책임 |
|---|---|
| [`lib/`](../../../../lib/) | 페이지, 계정 상호 작용, QR 코드 스캔 검토, 장치 보호 및 프로세스 구성 |
| [`signing/`](../../../../signing/) | 본 제품 Rust 서명 및 계정 파생 핵심 |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | 모바일 플랫폼 입력 및 장치 기능 |
| [`test/`](../../../../test/) | 지갑, 리뷰, 기기 보호 및 빌드 계약 반환 |
| [`scripts/`](../../../../scripts/) | 도구 선언, 고정 종속성 검사 및 독립적인 엔지니어링 어셈블리 |
| [`icons/`](../../../../icons/) | 지갑 아이콘 및 제품 체험 안내입니다. |

## 문서 및 라이센스

[상세 기능 및 리뷰 지침](../../../../CitizenWallet.md) · [네트워크 기반 CitizenApp](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

독립적인 자체 코드는 [MIT](../../../../LICENSE)를 채택하고 타사 코드 및 종속성은 해당 라이센스를 유지합니다.

---

이 번역은 기계 번역입니다. 명령, 경로 및 인터페이스 이름은 동일하게 유지되며 기술적 의미는 원래 중국어 간체 텍스트에 따릅니다. [简体中文](../../../../README.md)
