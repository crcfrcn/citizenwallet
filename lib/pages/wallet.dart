import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:citizenwallet/wallet/network.dart';
// 展示钱包账户列表，管理账户并受保护地查看助记词备份。 / Display the list of wallet accounts, manage accounts and view mnemonic phrase backups in a protected manne.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/wallet/mldsa.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/pages/account.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/scan.dart';
import 'package:citizenwallet/pages/qr.dart';

/// Lv2 钱包详情：钱包(master)名 + 助记词备份 + 账户列表 + 添加账户。 / Lv2 wallet details: wallet (master) name + mnemonic phrase backup + account list + add account.
///
/// 冷钱包按钱包存种子/助记词;助记词是钱包级根备份,在身份卡内展示(隐藏→确认→ / Cold wallet deposit seed by wallet/ mnemonic phrase; mnemonic phrase is a wallet-level root backup, which is displayed in the identity card (hide → confirm →
/// 生物识别→显示,防截屏、不可复制)。账户按 `//index` 派生,点账户进 Lv3。 / Biometric identification → display, anti-screenshot, non-copying). The account is derived according to `//index`, and click the account to enter Lv3.
class WalletDetailPage extends StatefulWidget {
  const WalletDetailPage({super.key, required this.wallet});

  final Wallet wallet;

  @override
  State<WalletDetailPage> createState() => _WalletDetailPageState();
}

class _WalletDetailPageState extends State<WalletDetailPage> {
  final WalletManager _walletManager = WalletManager();

  List<Account> _accounts = [];
  bool _loading = true;
  bool _addingAccount = false;

  String? _mnemonic;
  bool _mnemonicVisible = false;
  bool _screenshotGuardActive = false;
  Future<void>? _screenshotGuardOpening;
  int _securityEpoch = 0;

  void _displayNetworkChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    AddressDisplayNetwork.selected.addListener(_displayNetworkChanged);
    super.initState();
    _load();
  }

  @override
  void dispose() {
    AddressDisplayNetwork.selected.removeListener(_displayNetworkChanged);
    if (_screenshotGuardActive) {
      unawaited(ScreenshotGuard.disable(_onSecurityEvent));
    }
    super.dispose();
  }

  Future<void> _load() async {
    final accounts = await _walletManager.getAccounts(widget.wallet.masterId);
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      _loading = false;
    });
  }

  Future<void> _enableScreenshotGuard() {
    if (_screenshotGuardActive) return Future<void>.value();
    return _screenshotGuardOpening ??= _openScreenshotGuard();
  }

  Future<void> _openScreenshotGuard() async {
    try {
      await ScreenshotGuard.enable(_onSecurityEvent);
      if (!mounted) {
        await ScreenshotGuard.disable(_onSecurityEvent);
        return;
      }
      _screenshotGuardActive = true;
    } finally {
      _screenshotGuardOpening = null;
    }
  }

  void _onSecurityEvent(String event) {
    if (!mounted) return;
    if (event == 'screenshot_taken' ||
        event == 'screen_recording_started' ||
        event == 'protection_failed') {
      _securityEpoch++;
      if (event == 'protection_failed' && _screenshotGuardActive) {
        _screenshotGuardActive = false;
        unawaited(ScreenshotGuard.disable(_onSecurityEvent));
      }
      setState(() {
        _mnemonicVisible = false;
        _mnemonic = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            event == 'protection_failed'
                ? CitizenWalletApp.text("walletPhraseProtection")
                : event == 'screenshot_taken'
                    ? CitizenWalletApp.text("walletPhraseScreenshot")
                    : CitizenWalletApp.text("walletPhraseRecording"),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _revealMnemonic() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("walletRevealPhrase")),
        content: Text(CitizenWalletApp.text("walletPhraseWarning")),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(CitizenWalletApp.text("取消")),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: Text(CitizenWalletApp.text("uiView")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final epoch = _securityEpoch;
      // 在解封钱包助记词之前，等待原生保护确实启用。 / Before unblocking the wallet mnemonic phrase, wait for the native protection to be enabled.
      await _enableScreenshotGuard();
      if (!mounted ||
          !_screenshotGuardActive ||
          !ScreenshotGuard.canDisplaySensitiveContent ||
          epoch != _securityEpoch) {
        return;
      }
      final mnemonic = await _walletManager.getMasterMnemonic(
        widget.wallet.masterId,
      );
      // 解密期间若发生截屏、录屏或保护故障，不能把旧操作的结果重新展示。 / If screenshots, screen recordings or protection failures occur during decryption, the results of the old operation cannot be displayed again.
      if (!mounted ||
          !_screenshotGuardActive ||
          !ScreenshotGuard.canDisplaySensitiveContent ||
          epoch != _securityEpoch) {
        return;
      }
      setState(() {
        _mnemonic = mnemonic;
        _mnemonicVisible = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
          content: Text(CitizenWalletApp.text(
              "verificationFailed", {'arg0': walletErrorMessage(e)}))));
    }
  }

  /// 添加账户底部菜单：经典和量子各提供下一个、指定序号两个入口。 / Add the menu at the bottom of the account: Classic and Quantum provide two entrances for the next one and the specified serial number.
  void _showAddAccountSheet() {
    if (_addingAccount) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.textTertiary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (NativeMldsa.defaultAlgorithm == 1) ...[
                  _sheetItem(
                    icon: Icons.person_add_alt_1_outlined,
                    label: CitizenWalletApp.text("walletAddClassic"),
                    subtitle: CitizenWalletApp.text("walletDeriveClassic"),
                    onTap: () {
                      Navigator.pop(context);
                      _doAdd(pq: false);
                    },
                  ),
                  const SizedBox(height: 8),
                  _sheetItem(
                    icon: Icons.tag_rounded,
                    label: CitizenWalletApp.text("walletSpecifyClassic"),
                    subtitle: CitizenWalletApp.text("walletIndexHint",
                        {'arg0': WalletManager.maxAccountIndex}),
                    onTap: () {
                      Navigator.pop(context);
                      _promptIndexAndAdd(pq: false);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                _sheetItem(
                  icon: Icons.memory_outlined,
                  label: CitizenWalletApp.text("walletAddQuantum"),
                  subtitle: CitizenWalletApp.text("walletDeriveQuantum"),
                  onTap: () {
                    Navigator.pop(context);
                    _doAdd(pq: true);
                  },
                ),
                const SizedBox(height: 8),
                _sheetItem(
                  icon: Icons.radar_rounded,
                  label: CitizenWalletApp.text("walletSpecifyQuantum"),
                  subtitle: CitizenWalletApp.text("walletIndexHint",
                      {'arg0': WalletManager.maxAccountIndex}),
                  onTap: () {
                    Navigator.pop(context);
                    _promptIndexAndAdd(pq: true);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetItem({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.cardDecoration(),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(25),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Icon(icon, color: AppTheme.primaryLight, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: AppTheme.textTertiary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptIndexAndAdd({required bool pq}) async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("walletSpecifyIndex")),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '1–${WalletManager.maxAccountIndex}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(CitizenWalletApp.text("取消")),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(CitizenWalletApp.text("uiAdd")),
          ),
        ],
      ),
    );
    if (raw == null) return;
    final index = int.tryParse(raw.trim());
    if (index == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(CitizenWalletApp.text("walletIndexInvalid"))));
      return;
    }
    await _doAdd(index: index, pq: pq);
  }

  Future<void> _doAdd({int? index, required bool pq}) async {
    if (_addingAccount) return;
    setState(() => _addingAccount = true);
    try {
      await _walletManager.addAccount(widget.wallet.masterId,
          index: index, pq: pq);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(CitizenWalletApp.text(
                "walletAccountFailed", {'arg0': walletErrorMessage(e)}))),
      );
    } finally {
      if (mounted) setState(() => _addingAccount = false);
    }
  }

  Future<void> _openAccount(Account account) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AccountDetailPage(
          account: account,
          walletName: widget.wallet.walletName,
        ),
      ),
    );
    await _load();
  }

  String _shortAddress(String address) {
    if (address.length <= 16) return address;
    return '${address.substring(0, 8)}...${address.substring(address.length - 6)}';
  }

  Future<void> _openWalletScan() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ScanPage(wallet: widget.wallet)),
    );
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(CitizenWalletApp.text("uiWalletDetails")),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: CitizenWalletApp.text("扫码签名"),
            onPressed: _openWalletScan,
            icon: SvgPicture.asset(
              'assets/icons/scan-line.svg',
              width: 20,
              height: 20,
              colorFilter: const ColorFilter.mode(
                AppTheme.primaryLight,
                BlendMode.srcIn,
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildIdentityCard(),
                const SizedBox(height: 20),
                _buildAccountsSection(),
              ],
            ),
    );
  }

  Widget _buildIdentityCard() {
    return Container(
      decoration: AppTheme.cardDecoration(radius: AppTheme.radiusLg),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 上排：钱包图标 + 名称。 / Top row: wallet icon + name.
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_rounded,
                size: 22,
                color: AppTheme.primaryLight,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.wallet.walletName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 下方：助记词区（隐藏→确认→生物识别→显示，样式同账户私钥区）。 / Below: mnemonic phrase area (hide → confirm → biometric → display, the style is the same as the private key area of the account).
          _buildMnemonicArea(),
        ],
      ),
    );
  }

  Widget _buildMnemonicArea() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          CitizenWalletApp.text("walletPhraseSecret"),
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        if (!_mnemonicVisible)
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _revealMnemonic,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.visibility_off_rounded,
                      color: AppTheme.textTertiary,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Text(
                      CitizenWalletApp.text("walletPhraseTap"),
                      style: TextStyle(
                        color: AppTheme.textTertiary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.danger.withAlpha(15),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppTheme.danger.withAlpha(40)),
            ),
            // 纯 Text（非 SelectableText）→ 不可复制。 / Pure Text (non-SelectableText) → Cannot be copied.
            child: Text(
              _mnemonic ?? CitizenWalletApp.text("walletNoData"),
              style: const TextStyle(
                fontSize: 14,
                fontFamily: 'monospace',
                color: AppTheme.textPrimary,
                height: 1.6,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  CitizenWalletApp.text("walletPhraseBackup"),
                  style: TextStyle(
                    color: AppTheme.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _mnemonicVisible = false;
                  _mnemonic = null;
                }),
                icon: const Icon(Icons.visibility_off_rounded, size: 16),
                label: Text(CitizenWalletApp.text("walletHide")),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildAccountsSection() {
    return Container(
      decoration: AppTheme.cardDecoration(radius: AppTheme.radiusLg),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 8, 6),
            child: Row(
              children: [
                Text(
                  CitizenWalletApp.text("账户列表"),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _addingAccount ? null : _showAddAccountSheet,
                  child: Text(CitizenWalletApp.text("walletAddAccount")),
                ),
              ],
            ),
          ),
          ..._accounts.map(_buildAccountRow),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Text(
              CitizenWalletApp.text("walletRestoreAccounts"),
              style: TextStyle(fontSize: 11, color: AppTheme.textTertiary),
            ),
          ),
        ],
      ),
    );
  }

  /// 序号徽章:两位数以内 `#xx` 单行居中;三位数起 `#` 缩小减淡挪到方框左上角, / Serial number badge: within two digits `#xx` single line in the middle; from three digits `#` shrink and move to the upper left corner of the box,
  /// 数字另起一行居中并按位数自动缩小(序号上限 //19890604,整串单行会撑满方框)。 / The number starts with another line and automatically shrinks by digits (the upper limit of the serial number //19890604, the whole string of single lines will fill the box).
  Widget _buildIndexBadge(int index) {
    const numberStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: AppTheme.primaryLight,
    );
    if (index < 100) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('#$index', style: numberStyle),
      );
    }
    return SizedBox.expand(
      child: Stack(
        children: [
          const Positioned(
            top: 3,
            left: 5,
            child: Text(
              '#',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: AppTheme.textTertiary,
              ),
            ),
          ),
          Positioned.fill(
            top: 12,
            left: 3,
            right: 3,
            bottom: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$index', style: numberStyle),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountRow(Account account) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openAccount(account),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                alignment: Alignment.center,
                child: _buildIndexBadge(account.accountIndex),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.accountName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _shortAddress(account.cc58Address),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              // 二维码入口：不进账户详情就能出示该账户的账户码。 / QR code entrance: You can show the account code of the account without entering the account details.
              // 独立热区，点它不触发整行的 onTap。 / Independent hot zone, click it does not trigger the whole line of onTap.
              Semantics(
                button: true,
                label: CitizenWalletApp.text("walletAccountQr"),
                child: IconButton(
                  tooltip: CitizenWalletApp.text("walletAccountQr"),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => showWalletQrDialog(
                    context,
                    accountId: account.accountId,
                    accountName: account.accountName,
                    cc58Address: account.cc58Address,
                  ),
                  icon: const Icon(
                    Icons.qr_code_rounded,
                    size: 20,
                    color: AppTheme.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppTheme.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
