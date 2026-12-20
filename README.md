<!-- readme-language-menu:start -->
<div align="right">
<p>
<img src="assets/readme/language.svg" width="18" height="18" alt="语言"> <a href="README.md" lang="zh-CN" hreflang="zh-CN"><strong>简体中文 ✓</strong></a> · <a href="assets/i18n/zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a> · <a href="assets/i18n/en/README.md" lang="en" hreflang="en">English</a> · <a href="assets/i18n/de/README.md" lang="de" hreflang="de">Deutsch</a> · <a href="assets/i18n/fr/README.md" lang="fr" hreflang="fr">Français</a> · <a href="assets/i18n/ja/README.md" lang="ja" hreflang="ja">日本語</a> · <a href="assets/i18n/ko/README.md" lang="ko" hreflang="ko">한국어</a> · <a href="assets/i18n/hi/README.md" lang="hi" hreflang="hi">हिन्दी</a> · <a href="assets/i18n/th/README.md" lang="th" hreflang="th">ไทย</a> · <a href="assets/i18n/id/README.md" lang="id" hreflang="id">Bahasa Indonesia</a> · <a href="assets/i18n/ar/README.md" lang="ar" hreflang="ar">العربية</a> · <a href="assets/i18n/es/README.md" lang="es" hreflang="es">Español</a> · <a href="assets/i18n/it/README.md" lang="it" hreflang="it">Italiano</a> · <a href="assets/i18n/pt/README.md" lang="pt" hreflang="pt">Português</a> · <a href="assets/i18n/ru/README.md" lang="ru" hreflang="ru">Русский</a> · <a href="assets/i18n/tr/README.md" lang="tr" hreflang="tr">Türkçe</a> · <a href="assets/i18n/vi/README.md" lang="vi" hreflang="vi">Tiếng Việt</a>
</p>
</div>
<!-- readme-language-menu:end -->

<p align="center"><img src="assets/icons/citizen-logo.png" width="96" alt="公民钱包标志"></p>

# CitizenWallet · 公民钱包

**自己的钱包，自己做主。先看清要签什么，再由本人确认。**

公民钱包是面向 iOS、Android 的离线账户管理与扫码签名产品。它在独立设备上保存账户，审阅来自公民 App、节点或其他受支持产品的请求，通过响应二维码交回签名结果。

[开始使用](#start) · [扫码签名](#signing) · [审阅边界](#review) · [开发与构建](#build) · [源码导航](#source)

![离线钱包管理、审阅和确认的产品体验示意](assets/icons/story.gif)

## 产品分工

![联网产品生成请求，离线公民钱包审阅签名，联网产品继续提交和查询](assets/readme/overview.svg)

| 产品 | 负责的事情 |
|---|---|
| 公民 App、节点或工作台 | 发起业务、准备可审阅请求、广播交易、读取链上结果 |
| 公民钱包 | 创建和恢复账户、离线审阅、本人授权签名、出示响应码 |
| 公民链 Runtime | 验证签名、业务资格和链上规则，决定实际执行结果 |

钱包设备可以不联网。签名授权针对具体请求，签名完成与交易最终生效分别确认。

<a id="start"></a>

## 开始使用

### 获取软件

在[正式发布页面](https://github.com/crcfrcn/citizenwallet/releases)查看对应平台的交付及校验资料，或使用官网已开放的商店渠道。Android 的 APK 用于安装，AAB 用于商店分发；iOS 通过适用的商店或授权测试渠道安装，IPA 需要匹配的签名和分发资格。

### 准备自己的账户

1. 创建新钱包，或使用自己的助记词及必要恢复信息导入。
2. 按提示完成备份确认，保管好助记词和相应恢复资料。
3. 在同一钱包中管理派生账户，查看账户类型和地址；钱包名、账户名最多 10 个字。
4. 向联网产品出示账户二维码或公开地址。私钥和助记词留在自己的签名设备与备份中。

不同签名方式按各自规则派生账户；原生交易采用的阶段规则由目标链决定。软件更新或阶段变化不会自动转换账户、迁移余额。

<a id="signing"></a>

## 完成一次扫码签名

![准备账户、保护备份、扫描请求、审阅事项、出示响应码的流程](assets/readme/workflow.svg)

1. 在联网产品选择业务和签名账户，生成签名请求码。
2. 用公民钱包扫描请求，检查当前账户和实际业务含义。
3. 核对收款人、金额、链身份、机构、公民号或治理对象等相关字段。
4. 通过设备授权确认签名，出示签名响应二维码；不认可的请求可以取消。
5. 联网产品回扫响应码并继续提交，在原产品查看最终执行结果。

已过期、无法识别、解析冲突、账户不符、创世哈希或签名尾不合法、不支持的交易版本等请求会被拒签。敏感资料仅在设备保护条件满足时展示；截屏、录屏或保护失效会影响相应展示与授权流程。

<a id="review"></a>

## 能审阅哪些业务

| 类别 | 已接入场景 |
|---|---|
| 身份与授权 | 登录、公民身份确认、首次绑定、支持的换绑与岗位访问 |
| 资金操作 | 普通转账、个人多签、机构资金、跨链转出及本链外来资产转账 |
| 同钱包兑换 | 固定支付或固定到账的直接兑换，接收账户须为同一签名账户 |
| 公共治理 | 已登记的提案、投票、立法、升级与验证密钥等事项 |
| 其他授权 | 清算解密、充值信息确认，以及已登记的发布、部署授权 |

跨链转账移动原发行资产，收款人可以不同；同钱包兑换将本人持有的一种货币换成另一种，输出回到同一签名账户。钱包按请求中签入的内容审阅，不替联网产品创建跨链任务。

**绿色可签表示已登记请求完整解析、账户等离线校验通过。** 余额、资金池、市场价格、实际费率、链上登记、最终性和到账仍需联网侧验证。资料不足时显示创世哈希、资产编号和原始单位，不凭编号推定币种与精度。

<a id="build"></a>

## 开发、构建与交付

界面采用 Flutter / Dart，签名核心由本仓库 `signing/` 的 Rust 实现及共享协议接线提供。它与联网 App 独立维护和发布。

源码构建需要同级 `citizenchain/`，用于共享语言、二维码协议、签名认证及唯一完整链规。依赖与版本见 [pubspec.yaml](pubspec.yaml)、[签名核心声明](signing/Cargo.toml)和[工具声明](scripts/config.mjs)。

当前声明工具包括 Node.js `25.2.1`、Rust `1.97.1`、Flutter `3.47.2`；移动原生构建还需要相应 Android SDK/NDK、Xcode 和 CocoaPods。具体版本及正式交付步骤以[工作流](.github/workflows/)为准。

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

每次选择一个平台。当前本机入口读取声明的本机工具目录，核验固定 CC58 正式版本，装配完整链规和 Rust 签名库，在独立工程中构建。它输出 `TATA_COMPILE` 供签名、安装消费，并在结束后清理本轮临时现场；需由调用方在现场释放前完成产物消费。iOS 本机编译使用未签名应用，正式分发使用既有工作流。

构建产物应核对签名核心、链规、二维码协议与钱包界面属于同一交付。离线审阅回归与完整联网端—钱包—隔离链的设备验收分别进行。

<a id="source"></a>

## 源码导航

| 路径 | 职责 |
|---|---|
| [`lib/`](lib/) | 页面、账户交互、扫码审阅、设备保护与流程组织 |
| [`signing/`](signing/) | 本产品 Rust 签名和账户派生核心 |
| [`android/`](android/)、[`ios/`](ios/) | 移动平台输入与设备能力 |
| [`test/`](test/) | 钱包、审阅、设备保护及构建合同回归 |
| [`scripts/`](scripts/) | 工具声明、固定依赖核对与独立工程装配 |
| [`assets/icons/`](assets/icons/) | 本钱包图标及产品体验示意 |

## 文档与许可证

[详细功能与审阅说明](CitizenWallet.md) · [联网公民 App](https://github.com/crcfrcn/citizenapp) · [公民链](https://github.com/crcfrcn/citizenchain) · [公民 SDK](https://github.com/crcfrcn/citizensdk)

独立自有代码采用 [MIT](LICENSE)，第三方代码和依赖保留各自许可。

签名回归使用公民链 `runtime/genesis/gold/` 的共享金标，发布流程逐字节核对本仓夹具与链端真源。

### 公民付扫码签名

扫描公民付请求时，钱包显示目标链、付款账户、收款账户和本次金额。续费请求还显示月度或年度，机构操作显示岗位，终止请求显示合约编号和终止方。签名后由发起端提交；实际到账和续费状态由已最终确认的链上付款结果核验。
