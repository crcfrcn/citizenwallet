// 账户地址的显示偏好；签名校验不读取此设置。 / Address display preference, independent of signing.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citizenwallet/signing/registry.dart';

class AddressDisplayNetwork {
  AddressDisplayNetwork._();

  static const preferenceKey = 'address_display_network_id';
  static final selected =
      ValueNotifier<CitizenNetwork>(ChainRegistry.defaultNetwork);

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final id = preferences.getString(preferenceKey);
    if (id == null) {
      selected.value = ChainRegistry.defaultNetwork;
      return;
    }
    final saved = ChainRegistry.byId(id);
    if (saved == null || !saved.hasAddressFormat) {
      throw const FormatException('已选网络资料不可用');
    }
    selected.value = saved;
  }

  static Future<void> select(CitizenNetwork network) async {
    final registered = ChainRegistry.byId(network.id);
    if (registered == null || !registered.hasAddressFormat) {
      throw const FormatException('链规尚未配置 CC58 编号');
    }
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString(preferenceKey, registered.id)) {
      throw StateError('网络选择保存失败');
    }
    selected.value = registered;
  }
}
