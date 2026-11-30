// 定义固定账户码的账户标识载荷及解析。 / Define the account identification load and analysis of the fixed account code.

import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/qr_bodies.g.dart';

/// k = 5 账户码(**固定码**,envelope 顶层无 id / expires_at)。 / K = 5 account code (**fixed code**, envelope top layer no id / expires_at).
///
/// 语义 = 「这是**哪个账户**」。**钱包没有码,账户才有码** —— 一个钱包由多个账户组成, / Semantic = "This is **which account**". **The wallet has no code, only the account has the code** - A wallet consists of multiple accounts,
/// 二维码描述的始终是其中某一个账户。冷热两端都能生成。 / The QR code always describes one of the accounts. Both hot and cold ends can be generated.
///
/// body 只有一个单字母键: / Body has only one single-letter key:
///
/// - `n` = `account_id` 账户标识(`0x` 小写 64 位 hex) / - `n` = `account_id` account identification (`0x` small 64-digit hex)
///
/// **不得携带账户名、昵称、CID、CC58 或任何时效字段**:本机账户标签用户可随意改写、 / ** Do not bring account name, nickname, CID, CC58 or any time limit field**: Users of local account labels can rewrite at will,
/// 无任何链上或服务端约束,一旦进入二维码就会被扫码端当成对方公开身份显示。 / Without any on-chain or server constraints, once you enter the QR code, it will be displayed by the scanning end as the public identity of the other party.
/// 展示用 CC58 由扫码端从 `n` 自行派生。 / CC58 for display is derived from `n` by the scanning terminal.
///
/// 冷热两端按同一公开 QR_V1 账户码字段合同交互。 / The hot and cold ends interact according to the same public QR_V1 account code field contract.
class AccountIdCodeBody implements QrBody {
  const AccountIdCodeBody({required this.accountId});

  /// 小写 `0x` 加 64 位十六进制,即 sr25519 公钥原字节。 / The case `0x` plus 64-bit hexadecimal, that is, the original byte of sr25519 public key.
  final String accountId;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'n': accountId,
      };

  static AccountIdCodeBody fromJson(Map<String, dynamic> data) {
    GeneratedQrBodySchema.validateBody(QrKind.accountIdCode.code, data);
    return AccountIdCodeBody(accountId: data['n'] as String);
  }
}

// 定义用于通讯录的固定用户码及其CID资料载荷。 / Define the fixed user code used in the address book and its CID data load.

/// k = 3 用户码(**固定码**,envelope 顶层无 id / expires_at)。 / K = 3 user code (**fixed code**, envelope top layer no id / expires_at).
///
/// 语义 = 「这是**谁**」。全 App 唯一能写入通讯录的码,只有已注册 CID 的人才有。 / Semantic = "This is **who**". The only code that can be written to the address book in the whole App is only available to those who have registered with CID.
///
/// body 键全部单字母(与 k=1/k=2 同风格,单字母全局注册表见 `QrKind` 文档注释): / The body key is all single letters (same style as k=1/k=2, see `QrKind` document comments for the single-letter global registry):
///
/// - `c` = `cid_number` 身份主键 / - `c` = `cid_number` identity primary key
/// - `n` = `account_id` 账户标识(`0x` 小写 64 位 hex) / - `n` = `account_id` account identification (`0x` small 64-digit hex)
///
/// **不得携带昵称**:本机可随意改写、无任何链上或服务端约束,一旦进码就会被扫码端 / **No nicknames allowed**: This machine can be rewritten at will, without any on-chain or server-side constraints, and once the code is entered, it will be scanned.
/// 当成对方公开身份显示,是冒名风险。扫码端应按 `c` 从服务端拉真实公开资料。 / If the other party's public identity is displayed, it is a risk of impersonation. The scanning end should press `c` to pull the real public information from the server.
///
/// **不得携带 CC58**:CC58 只是给人看的展示形态,机器一律用 `account_id`; / **Do not carry CC58**: CC58 is just a display form for people to see, and all machines use `account_id`;
/// 展示用 CC58 由扫码端自行派生。 / CC58 for display is derived from the scanning end by itself.
///
/// 冷热两端按同一公开 QR_V1 用户码字段合同交互。 / The hot and cold ends interact according to the same public QR_V1 user code field contract.
/// CID 字符集白名单:仅 ASCII 字母数字与连字符。 / CID character set whitelist: only ASCII alphanumeric characters and hyphens.
///
/// 只查「非空 + 无首尾空格 + 字节长度」挡不住零宽字符:`"\u200BCN...\u200B".trim()` / Only check "non-empty + no beginning and end space + byte length" can't block zero-width characters:`"\u200BCN...\u200B".trim()`
/// 与原串完全相同(Dart 的 trim 不把 U+200B 当空白),纯零宽串也能通过全部检查。 / Exactly the same as the original string (Dart's trim does not take U+200B as a blank), and the pure zero-width string can also pass the full check.
/// `account_id` 因为有锚定正则天然免疫,CID 必须显式加白名单。 / `account_id` Because there is anchored regular natural immunity, CID must explicitly add a white list.
class UserContactBody implements QrBody {
  const UserContactBody({
    required this.cidNumber,
    required this.accountId,
  });

  /// 身份主键 CID 号(永久,换绑不变)。 / Identity primary key CID number (permanent, change the binding unchanged).
  final String cidNumber;

  /// 小写 `0x` 加 64 位十六进制,即 sr25519 公钥原字节。 / The case `0x` plus 64-bit hexadecimal, that is, the original byte of sr25519 public key.
  final String accountId;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'c': cidNumber,
        'n': accountId,
      };

  static UserContactBody fromJson(Map<String, dynamic> data) {
    GeneratedQrBodySchema.validateBody(QrKind.userContact.code, data);
    return UserContactBody(
      cidNumber: data['c'] as String,
      accountId: data['n'] as String,
    );
  }
}
