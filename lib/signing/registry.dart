// 读取本地链规并定义离线签名动作参数。 / Local chain specs and offline signing actions.

import 'dart:convert';
import 'package:citizen_protocol/review.dart' show ReviewNetwork;
export 'package:citizen_protocol/review.dart'
    show PalletRegistry, InstitutionCode;
import 'package:flutter/services.dart' show rootBundle, AssetManifest;

/// CN仅为默认展示选择；身份资料读取公民链公共完整链规，不限制通用签名目标。 / CN is only the display default; complete shared chain specifications identify signing targets.
class ChainConstants {
  const ChainConstants._();
  static int get cc58Prefix => ChainRegistry.defaultNetwork.cc58Format!;
  static String get genesisHash => ChainRegistry.defaultNetwork.genesisHash!;
  static bool supportsTransactionVersion(int version) =>
      version > 0 && version < 0xffffffff;
}

class CitizenNetwork implements ReviewNetwork {
  const CitizenNetwork(
      {required this.id,
      required this.enabled,
      required this.name,
      required this.countryCode,
      required this.cc58Format,
      this.genesisHash,
      this.tokenSymbol,
      this.tokenDecimals,
      required this.countryName});
  @override
  final String id, name, countryCode;
  final bool enabled;
  @override
  final int? cc58Format;
  @override
  final String? genesisHash, tokenSymbol;
  @override
  final Map<String, String> countryName;
  @override
  final int? tokenDecimals;
  @override
  String get title => '${countryName['short_name_zh']}公民链';
  bool get hasAddressFormat => cc58Format != null;
}

/// 读取公民链唯一完整JSON的随包资源，与地址展示偏好分离。 / Read bundled copies of the chain owner’s canonical complete JSON, independently of address display preference.
class ChainRegistry {
  ChainRegistry._();
  static const defaultCountryCode = 'CN';
  static List<CitizenNetwork> _networks = const [];
  static CitizenNetwork get defaultNetwork => _networks.singleWhere(
      (network) => network.countryCode == defaultCountryCode,
      orElse: () => throw StateError('默认国家链规不可用'));
  static List<CitizenNetwork> get networks => _networks;
  static CitizenNetwork? byId(String? id) {
    for (final network in _networks) {
      if (network.id == id) return network;
    }
    return null;
  }

  static bool isGenesisHash(String? value) =>
      value != null &&
      RegExp(r'^0x[0-9a-f]{64}$').hasMatch(value) &&
      value != '0x${'0' * 64}';
  static CitizenNetwork? byGenesis(String? hash) {
    // 地址展示可用全部国家资料，签名链身份只匹配已启用的非空创世哈希。
    if (!isGenesisHash(hash)) return null;
    for (final network in _networks) {
      if (network.enabled && network.genesisHash == hash) return network;
    }
    return null;
  }

  static Future<void> load() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final files = manifest
        .listAssets()
        .where((path) =>
            path.startsWith('assets/chains/') && path.endsWith('.json'))
        .toList()
      ..sort();
    if (files.isEmpty) throw const FormatException('缺少公民链完整链规资源');
    final sources = await Future.wait(files.map(rootBundle.loadString));
    loadSpecs(
        sources.map((source) => jsonDecode(source) as Map<String, dynamic>));
  }

  static void loadSpecs(Iterable<Map<String, dynamic>> specs) {
    final ids = <String>{}, prefixes = <int>{}, hashes = <String>{};
    final networks = <CitizenNetwork>[];
    for (final row in specs) {
      final properties = row['properties'] as Map<String, dynamic>;
      final id = row['id'] as String,
          country = properties['countryCode'] as String;
      final rawNames = properties['countryName'];
      const fields = {
        'full_name',
        'short_name',
        'full_name_zh',
        'short_name_zh',
        'full_name_en',
        'short_name_en'
      };
      if (rawNames is! Map<String, dynamic> ||
          rawNames.values.any((name) => name is! String)) {
        throw const FormatException('国家名称六字段无效');
      }
      final names = Map<String, String>.from(rawNames);
      if (names.length != fields.length ||
          !names.keys.toSet().containsAll(fields) ||
          names.values.any((name) =>
              name.isEmpty ||
              name.trim() != name ||
              RegExp(r'[\x00-\x1f\x7f-\x9f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]')
                  .hasMatch(name))) {
        throw const FormatException('国家名称六字段无效');
      }
      final prefix = properties['cc58Format'] as int?;
      final genesis = properties['genesisHash'] as String?;
      final decimals = properties['tokenDecimals'] as int?;
      final enabled = properties['enabled'];
      if (enabled is! bool || (enabled && genesis == null) || id.isEmpty ||
          !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
          !ids.add(id) ||
          prefix != null &&
              (prefix < 1 || prefix > 2027 || !prefixes.add(prefix)) ||
          genesis != null &&
              (!isGenesisHash(genesis) || !hashes.add(genesis)) ||
          decimals != null && (decimals < 0 || decimals > 255)) {
        throw const FormatException('链规参数无效');
      }
      networks.add(CitizenNetwork(
          id: id,
          enabled: enabled,
          name: row['name'] as String? ?? id,
          countryCode: country,
          cc58Format: prefix,
          genesisHash: genesis,
          tokenSymbol: properties['tokenSymbol'] as String?,
          tokenDecimals: decimals,
          countryName: Map.unmodifiable(names)));
    }
    networks.sort((left, right) {
      if (left.id == right.id) return 0;
      if (left.hasAddressFormat && right.hasAddressFormat) {
        return left.cc58Format!.compareTo(right.cc58Format!);
      }
      if (left.hasAddressFormat) return -1;
      if (right.hasAddressFormat) return 1;
      return left.countryCode.compareTo(right.countryCode);
    });
    _networks = List<CitizenNetwork>.unmodifiable(networks);
  }
}
