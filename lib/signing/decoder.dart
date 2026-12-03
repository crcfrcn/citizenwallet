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
  static protocol.DecodedPayload? decode(String payloadHex,
          {String? expectedAction, CitizenNetwork? network}) =>
      protocol.PayloadDecoder.decode(payloadHex,
          expectedAction: expectedAction,
          context: walletReviewContext(network: network));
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
