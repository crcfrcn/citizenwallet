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

/// 固定用户码保存公民 App 用户的 CID 及其身份登记链。
class UserContactBody implements QrBody {
  const UserContactBody({
    required this.cidNumber,
    required this.chainId,
    required this.genesisHash,
  });

  final String cidNumber;
  final String chainId;
  final String genesisHash;

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'c': cidNumber,
        'chain_id': chainId,
        'genesis_hash': genesisHash,
      };

  static UserContactBody fromJson(Map<String, dynamic> data) {
    GeneratedQrBodySchema.validateBody(QrKind.userContact.code, data);
    return UserContactBody(
      cidNumber: data['c'] as String,
      chainId: data['chain_id'] as String,
      genesisHash: data['genesis_hash'] as String,
    );
  }
}
