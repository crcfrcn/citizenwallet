// 从生成注册表取得签名动作中文名，拒绝未登记动作。 / Obtain the Chinese name of the signature action from the generated registration form, and reject the unregistered action.

import 'package:citizenwallet/protocol/qr_action_registry.g.dart';

/// 交易 action 英文标识 → 中文显示名映射。 / Transaction action English logo → Chinese display name mapping.
///
/// 钱包 UI 显示时查此表翻译，未命中必须红色拒绝，不允许原样显示英文。 / Check the translation of this form when the wallet UI is displayed. If it is not hit, it must be rejected in red, and English is not allowed to be displayed as it is.
/// 本表直接来自 qr-protocol 生成文件，禁止在钱包端另写第二套动作名。 / This table is directly from the qr-protocol generated file, and it is forbidden to write another set of action names on the wallet side.
const Map<String, String> actionLabels =
    GeneratedQrActionRegistry.actionLabelZhByKey;

/// QR 数字 action → decoder action_key。 / QR number action → decoder action_key.
///
/// 这里用于无法解码 payload 时仍能判断“动作是否已登记并有中文名”。 / It is used here to judge whether "the action has been registered and has a Chinese name" when the payload cannot be decoded.
/// UI 只能显示中文动作名；查不到时必须红色拒绝。 / UI can only display the Chinese action name; if it can't be found, it must be rejected in red.
const Map<int, String> actionKeyByCode =
    GeneratedQrActionRegistry.actionKeyByCode;

String? actionLabelForDecodedAction(String actionKey) =>
    actionLabels[actionKey];

String? actionLabelForQrAction(int actionCode) {
  final actionKey = actionKeyByCode[actionCode];
  if (actionKey == null) return null;
  return actionLabels[actionKey];
}

bool hasFieldLabel(String key) => fieldLabelTextOrNull(key) != null;

/// reviewFields key → 中文字段名；未登记返回 null,调用方必须红色拒绝。 / reviewFields key → Chinese field name; unregistered return null, the caller must reject in red.
///
/// 标签唯一真源 = qr-protocol 生成表(fields.yaml)。不得在此加英文兜底, / The sole source of labels is the generated qr-protocol table, fields.yaml. Do not add an English fallback here,
/// 否则未登记字段会以英文 key 泄漏到确认页(如历史上 `amount_yuan` 被 / Otherwise, the unregistered field will be leaked to the confirmation page in English key (for example, `amount_yuan` in history is
/// `amount_` 前缀规则误拆成「yuan金额」)。 / The prefix rule of `amount_` is mistakenly disassembled into "yuan amount").
String? fieldLabelTextOrNull(String key) {
  return GeneratedQrActionRegistry.fieldLabelForKey(key);
}

/// reviewFields key → 中文字段名。 / reviewFields key → Chinese field name.
///
/// 仅保留给既有测试和非签名确认辅助场景；真正签名放行必须使用 / Only reserved for existing test and non-signature confirmation auxiliary scenarios; real signature release must be used
/// [fieldLabelTextOrNull] / [hasFieldLabel]。未登记字段直接抛错,不能生成展示兜底。 / fieldLabelTextOrNull / hasFieldLabel. Throw immediately for unregistered fields rather than inventing fallback display text.
String fieldLabelText(String key) {
  final label = fieldLabelTextOrNull(key);
  if (label == null) {
    throw StateError('签名字段缺少中文名称');
  }
  return label;
}
