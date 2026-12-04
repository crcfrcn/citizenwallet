<!-- readme-language-menu:start -->
<div align="right">
<details>
<summary><img src="../../language.svg" width="18" height="18" alt="Language"> <strong>English</strong></summary>

<p>
<a href="../../../../README.md" lang="zh-CN" hreflang="zh-CN">简体中文</a><br>
<a href="../zh-TW/README.md" lang="zh-TW" hreflang="zh-TW">繁體中文</a><br>
<a href="../en/README.md" lang="en" hreflang="en">English ✓</a><br>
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

<p align="center"><img src="../../../../icons/citizen-logo.png" width="96" alt="CitizenWallet logo"></p>

# CitizenWallet

**It’s your own wallet and you make the decision yourself. Read clearly what you want to sign first, and then confirm it in person.**

CitizenWallet is an offline account management and QR code signature product for iOS and Android. It saves accounts on independent devices, reviews requests from CitizenApp, nodes or other supported products, and returns signed results by responding to QR codes.

[Get started](#start) · [QR signing](#signing) · [Review boundaries](#review) · [Development and builds](#build) · [Source code navigation](#source)

![Illustration of offline wallet management, review and confirmation](../../../../icons/story.gif)

## Product division of labor

![The online product prepares a request, CitizenWallet reviews and signs offline, and the online product submits it and checks the result](overview.svg)

| Products | Responsible things |
|---|---|
| CitizenApp, node or workbench | Initiate business, prepare reviewable requests, broadcast transactions, and read on-chain results |
| CitizenWallet | Create and restore accounts, review offline, authorize signature, present response code |
| CitizenChain Runtime | Verify signatures, business qualifications and on-chain rules to determine actual execution results |

The wallet device does not need to be connected to the Internet. Signature authorization is for specific requests, and signature completion and final transaction effectiveness are confirmed separately.

<a id="start"></a>

## Get started

### Get software

Check the delivery and verification data of the corresponding platform on the [Official releases](https://github.com/crcfrcn/citizenwallet/releases), or use the store channels that have been opened on the official website. Android's APK is used for installation, AAB is used for store distribution; iOS is installed through the applicable store or authorized test channel, and IPA requires matching signing and distribution qualifications.

### Prepare your own account

1. Create a new wallet or import it with your own mnemonic phrase and necessary recovery information.
2. Follow the prompts to complete the backup confirmation, and keep the mnemonic phrase and corresponding recovery data.
3. Manage derivative accounts in the same wallet, view account type and address; wallet name and account name can be up to 10 characters.
4. Present the account QR code or public address to the connected product. The private key and mnemonic phrase remain on your own signing device and backup.

Different signature methods derive accounts according to their own rules; the stage rules used in native transactions are determined by the target chain. Software updates or stage changes will not automatically convert accounts or migrate balances.

<a id="signing"></a>

## Complete a scan and sign

![Prepare accounts, protect backups, scan a request, review the action and display the response code](workflow.svg)

1. Select the business and signature account in the online product and generate a signature request code.
2. Use CitizenWallet to scan the request to check the current account and actual business meaning.
3. Check relevant fields such as payee, amount, chain identity, institution, CID or governance object.
4. Confirm the signature through device authorization and present the signature response QR code; requests that are not approved can be canceled.
5. The networked product scans back the response code and continues to submit, and the final execution result is viewed on the original product.

Requests such as expired, unrecognizable, parsing conflicts, account inconsistencies, invalid creation hash or signature tail, and unsupported transaction versions will be rejected. Sensitive data will only be displayed when device protection conditions are met; screenshots, screen recordings, or protection failure will affect the corresponding display and authorization process.

<a id="review"></a>

## What businesses can be reviewed?

| Category | Already connected to the scene |
|---|---|
| Identity and Authorization | Login, citizenship confirmation, first binding, supported binding changes and job access |
| Fund operations | Ordinary transfers, personal multi-signatures, institutional funds, cross-chain transfers and external asset transfers within this chain |
| Exchange with wallet | For direct exchange of fixed payment or fixed deposit, the receiving account must be the same signature account |
| public governance | Registered proposals, votes, legislation, upgrades and verification keys, etc. |
| Other authorizations | Liquidation decryption, recharge information confirmation, and registered release and deployment authorization |

Cross-chain transfer moves the original issued assets, and the payee can be different; exchange in the same wallet exchanges one currency held by the person for another, and the output is returned to the same signature account. The wallet reviews the content checked in the request and does not create cross-chain tasks for networked products.

**green signable indicates that the registration request has been fully parsed and the account and other offline verification has passed.** balance, fund pool, market price, actual rate, on-chain registration, finality and arrival still need to be verified by the network side. When the data is insufficient, the creation hash, asset number and original unit will be displayed, and the currency and accuracy will not be inferred based on the number.

<a id="build"></a>

## Develop, build and deliver

The interface uses Flutter/Dart, and the signature core is provided by the Rust implementation and shared protocol wiring of this repository `signing/`. It is maintained and published independently from the Internet App.

Source code construction requires the same level `citizenchain/`, which is used for sharing language, QR code protocol, signature authentication and unique complete chain specifications. For dependencies and versions, see [pubspec.yaml](../../../../pubspec.yaml), [Signing-core configuration](../../../../signing/Cargo.toml), and [Tool declarations](../../../../scripts/config.mjs).

Current declaration tools include Node.js `25.2.1`, Rust `1.97.1`, and Flutter `3.47.2`; mobile native builds also require the corresponding Android SDK/NDK, Xcode, and CocoaPods. The specific version and official delivery steps are subject to [Workflows](../../../../.github/workflows/).

```sh
node scripts/build.mjs compile android
node scripts/build.mjs compile ios
```

Choose one platform at a time. The current native entry reads the declared native tool directory, verifies the fixed CC58 official version, assembles the complete chain specification and Rust signature library, and builds it in an independent project. It outputs `TATA_COMPILE` for signature, installation and production, and cleans up the current round of temporary site after completion; the caller needs to complete product production before the site is released. iOS native compilation uses unsigned apps, and official distribution uses existing workflows.

When building a product, you should check that the signature core, chain specifications, QR code protocol and wallet interface are delivered in the same manner. Offline review and return and equipment acceptance of the complete network terminal-wallet-isolation chain are conducted separately.

<a id="source"></a>

## Source code navigation

| path | Responsibilities |
|---|---|
| [`lib/`](../../../../lib/) | Page, account interaction, QR code scanning review, device protection and process organization |
| [`signing/`](../../../../signing/) | This product Rust signature and account derivation core |
| [`android/`](../../../../android/)、[`ios/`](../../../../ios/) | Mobile platform input and device capabilities |
| [`test/`](../../../../test/) | Wallet, review, device protection and build contracts return |
| [`scripts/`](../../../../scripts/) | Tool declaration, fixed dependency checking and independent engineering assembly |
| [`icons/`](../../../../icons/) | This wallet icon and product experience instructions |

## Documentation and License

[Detailed features and review guide](../../../../CitizenWallet.md) · [Online CitizenApp](https://github.com/crcfrcn/citizenapp) · [CitizenChain](https://github.com/crcfrcn/citizenchain) · [CitizenSDK](https://github.com/crcfrcn/citizensdk)

Independent own code adopts [MIT](../../../../LICENSE), and third-party code and dependencies retain their respective licenses.

---

Machine-translated draft. Commands, paths and API identifiers are preserved. Refer to the Simplified Chinese source for technical meaning. [简体中文](../../../../README.md)
