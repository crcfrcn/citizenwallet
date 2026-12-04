<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="語言"> <strong>繁體中文</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文 ✓</a><br>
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
<a href="../ko/README.md" lang="ko" hreflang="ko">한국어</a><br>
<a href="../id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a><br>
<a href="../vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a><br>
<a href="../th/README.md" lang="th" hreflang="th">ไทย</a><br>
<a href="../tr/README.md" lang="tr" hreflang="tr">Türkçe</a><br>
</p>
</details>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="公民錢包標誌"></p>

# CitizenWallet · 公民錢包

**自己的錢包，自己做主。先看清要簽什麼，再由本人確認。**

公民錢包是 iOS、Android 的離線帳號管理與掃碼簽章產品。它在獨立設備上保存帳戶，審閱來自公民 App、節點或其他受支援產品的請求，透過回應二維碼交回簽名結果。

[開始使用](#start) · [掃碼簽名](#signing) · [審閱邊界](#review) · [開發與構建](#build) · [原始碼導航](#source)

![離線錢包管理、審閱和確認的產品體驗示意](../../../../icons/story.gif)

## 產品分工

![聯網產品生成請求，離線公民錢包審閱簽名，聯網產品繼續提交和查詢](overview.svg)

| 產品 | 負責的事情 |
|---|---|
| 公民 App、節點或工作台 | 發起業務、準備可審閱請求、廣播交易、讀取鏈上結果 |
| 公民錢包 | 建立和恢復帳號、離線審閱、本人授權簽名、出示回應碼 |
| 公民鏈 Runtime | 驗證簽名、業務資格和鏈上規則，決定實際執行結果 |

錢包設備可以不連網。簽名授權針對具體請求，簽名完成與交易最終生效分別確認。

<a id="start"></a>

## 開始使用

### 取得軟體

在[正式發布頁面](https://github.com/crcfrcn/citizenwallet/releases)查看對應平台的交付及校驗資料，或使用官網已開放的商店管道。 Android 的 APK 用於安裝，AAB 用於商店分發；iOS 透過適用的商店或授權測試管道安裝，IPA 需要匹配的簽名和分發資格。

### 準備自己的帳戶

1. 建立新錢包，或使用自己的助記詞及必要恢復資訊導入。
2. 按提示完成備份確認，保管好助記詞及對應恢復資料。
3. 在同一錢包中管理派生帳戶，查看帳戶類型和地址；錢包名稱、帳戶名稱最多 10 個字。
4. 向連網產品出示帳戶二維碼或公開地址。私鑰和助記詞留在自己的簽名設備與備份中。

不同簽章方式依各自規則派生帳戶；原生交易採用的階段規則由目標鏈決定。軟體更新或階段變更不會自動轉換帳戶、遷移餘額。

<a id="signing"></a>

## 完成一次掃碼簽名

![準備帳戶、保護備份、掃描請求、審閱事項、出示響應碼的流程](workflow.svg)

1. 在連網產品選擇業務和簽章帳戶，產生簽章請求碼。
2. 用公民錢包掃描請求，檢查目前帳戶和實際業務意義。
3. 核對收款人、金額、連鎖身分、機構、公民號或治理對像等相關欄位。
4. 透過設備授權確認簽名，出示簽名回應二維碼；不認可的請求可以取消。
5. 連網產品回掃回應碼並繼續提交，在原產品查看最終執行結果。

已過期、無法識別、解析衝突、帳戶不符、創世哈希或簽名尾不合法、不支援的交易版本等請求會被拒簽。敏感資料僅在裝置保護條件滿足時展示；截圖、錄影或保護失效會影響對應展示與授權流程。

<a id="review"></a>

## 能審閱哪些業務

| 類別 | 已存取場景 |
|---|---|
| 身分與授權 | 登入、公民身份確認、首次綁定、支援的換綁與職位訪問 |
| 資金操作 | 普通轉帳、個人多簽、機構資金、跨鏈轉出及本鏈外來資產轉賬 |
| 同錢包兌換 | 固定支付或固定到帳的直接兌換，接收帳戶須為同一簽名帳戶 |
| 公共治理 | 已登記的提案、投票、立法、升級與驗證金鑰等事項 |
| 其他授權 | 清算解密、儲值資訊確認，以及已登記的發布、部署授權 |

跨鏈轉帳移動原發行資產，收款人可以不同；同錢包兌換將本人持有的一種貨幣換成另一種，輸出回到同一簽名帳戶。錢包依請求中簽入的內容審閱，不替連網產品創建跨鏈任務。

**綠色可簽表示已登記請求完整解析、帳戶等離線校驗通過。** 餘額、資金池、市場價格、實際費率、鏈上登記、最終性和到帳仍需連網側驗證。資料不足時顯示創世哈希、資產編號及原始單位，不憑編號推定幣種與精確度。

<a id="build"></a>

## 開發、建置與交付

介面採用 Flutter / Dart，簽章核心由本倉儲 `signing/` 的 Rust 實作及共用協定接線提供。它與聯網 App 獨立維護和發布。

原始碼建置需要同級`citizenchain/`，用于共享语言、二维码协议、签名认证及唯一完整链规。依賴與版本見[pubspec.yaml](../../../../pubspec.yaml)、[簽名核心聲明](../../../../signing/Cargo.toml)和[工具聲明](../../../../scripts/config.mjs)。

目前聲明工具包括 Node.js `25.2.1`、Rust `1.97.1`、Flutter `3.47.2`；行動原生建置也需要對應 Android SDK/NDK、Xcode 和 CocoaPods。具體版本及正式交付步驟以[工作流](../../../../.github/workflows/)為準。

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

每次選擇一個平台。目前本機入口讀取聲明的本機工具目錄，核驗固定 CC58 正式版本，組裝完整鏈規和 Rust 簽章庫，在獨立工程中建置。它輸出 `TATA_COMPILE` 供簽名、安裝消費，並在結束後清理本輪臨時現場；需由調用方在現場釋放前完成產物消費。 iOS 本機編譯使用未簽名應用，正式分發使用既有工作流程。

建構產物應核對簽章核心、鏈規、二維碼協定與錢包介面屬於同一交付。離線審閱迴歸與完整連網端—錢包—隔離鏈的設備驗收分別進行。

<a id="source"></a>

## 原始碼導航

| 路徑 | 職責 |
|---|---|
| [`lib/`](../../../../lib/) | 頁面、帳號互動、掃碼審閱、設備保護與流程組織 |
| [`signing/`](../../../../signing/) | 本產品 Rust 簽章和帳號衍生核心 |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | 行動平台輸入與設備能力 |
| [`test/`](../../../../test/) | 錢包、審閱、設備保護及建構合約回歸 |
| [`scripts/`](../../../../scripts/) | 工具聲明、固定依賴核對與獨立工程組裝 |
| [`icons/`](../../../../icons/) | 本錢包圖示及產品體驗示意 |

## 文件與許可證

[詳細功能與審閱說明](../../../../CitizenWallet.md) · [聯網公民 App](https://github.com/crcfrcn/citizenapp) · [公民鏈](https://github.com/crcfrcn/citizenchain) · [公民 SDK](https://github.com/crcfrcn/citizensdk)

獨立自有程式碼採用 [MIT](../../../../LICENSE)，第三方程式碼和依賴保留各自授權。

---

本譯文為機器翻譯稿；指令、路徑和介面名稱保持原樣，技術意義以簡體中文原文為準。 [简体中文](../../../../README.md)
