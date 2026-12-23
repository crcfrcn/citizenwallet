// 本产品只装配链资料及地址接口，实际审阅实现归公共协议包。
// Product-specific public context adapter; review implementation belongs to citizen_protocol.
import 'dart:typed_data';
import 'package:language/language.dart';
import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:citizen_protocol/review.dart' as protocol;
import 'package:citizenwallet/protocol/cc58.dart';
import 'package:citizenwallet/signing/registry.dart';
export 'package:citizen_protocol/review.dart'
    show
        DecodedPayload,
        SigningPayloadContext,
        DecodedCidAccountAuthorizationTemplate;

protocol.ReviewContext walletReviewContext({CitizenNetwork? network}) =>
    protocol.ReviewContext(
        network: network,
        networkByGenesis: ChainRegistry.byGenesis,
        encodeAddress: encodeCc58Address,
        translate: (message, values) => Language.reviewText(
            Language.forLocale(CitizenWalletApp.locale), message, values));

class PayloadDecoder {
  static bool supportsAction(int action) {
    final module = action >> 8;
    final index = action & 0xff;
    // 复用编号必须同时匹配共享协议动作，旧请求不能按新出款签名。
    const payments = ['citizenpay_once', 'citizenpay_perout',
      'citizenpay_orgout', 'sign_org_payout'];
    // 设置费率上限只允许 Root，普通钱包不能直接签署。
    if (module == 19) {
      return index <= 9 && index != 6 &&
          protocol.QrActions.actionKeyForCode(action) != null;
    }
    if (module != 23) return true;
    return index < payments.length &&
        protocol.QrActions.actionKeyForCode(action) == payments[index];
  }

  static protocol.DecodedPayload? decode(String payloadHex,
          {String? expectedAction, CitizenNetwork? network}) {
    final decoded = protocol.PayloadDecoder.decode(payloadHex,
          expectedAction: expectedAction,
          context: walletReviewContext(network: network));
    if (decoded == null) return null;
    final code = protocol.QrActions.fromDecodedAction(decoded.action);
    return supportsAction(code) ? decoded : null;
  }

  static protocol.SigningPayloadContext? readSigningPayloadContext(
          Uint8List bytes) =>
      protocol.PayloadDecoder.readSigningPayloadContext(bytes);
  static protocol.DecodedCidAccountAuthorizationTemplate?
      readCidOccupyAuthorizationTemplate(Uint8List bytes) =>
          protocol.PayloadDecoder.readCidOccupyAuthorizationTemplate(bytes);
  static protocol.DecodedCidAccountAuthorizationTemplate?
      readCidRebindAuthorizationTemplate(Uint8List bytes) =>
          protocol.PayloadDecoder.readCidRebindAuthorizationTemplate(bytes);
}
