import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:citizenwallet/wallet/network.dart';
// 展示单个账户的公开信息、账户码和受生物识别保护的私钥。 / Display the public information, account code and private key protected by biometric identification of a single account.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/qr.dart';

/// Lv3 账户详情：某钱包(master)下单个账户的 AccountId、CC58、私钥（账户名可点击改名）。 / Lv3 account details: AccountId, CC58, private key of a single account under a wallet (master) (the account name can be changed by clicking).
///
/// model B 全 `//index`：每账户私钥（child mini-secret）独立、单向,导出单账户只 / Model B full `//index`: each account private key (child mini-secret) independent, one-way, export single account only
/// 暴露该账户,不牵连根/兄弟。私钥展示前需生物识别 + 防截屏 + 纯文本不可复制。 / Expose the account and don't involve root/brother. Before the private key is displayed, biometric identification + anti-screenshot + plain text cannot be copied.
class AccountDetailPage extends StatefulWidget {
  const AccountDetailPage({
    super.key,
    required this.account,
    required this.walletName,
  });

  final Account account;
  final String walletName;

  @override
  State<AccountDetailPage> createState() => _AccountDetailPageState();
}

class _AccountDetailPageState extends State<AccountDetailPage>
    with WidgetsBindingObserver {
  final WalletManager _walletManager = WalletManager();

  late String _accountName;

  String? _privateKey;
  bool _privateKeyVisible = false;
  bool _screenshotGuardActive = false;
  Future<void>? _screenshotGuardOpening;
  DialogRoute<void>? _privateKeyCodeRoute;
  int _securityEpoch = 0;

  void _displayNetworkChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    AddressDisplayNetwork.selected.addListener(_displayNetworkChanged);
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _accountName = widget.account.accountName;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AddressDisplayNetwork.selected.removeListener(_displayNetworkChanged);
    _privateKey = null;
    scheduleMicrotask(_dismissPrivateKeyCode);
    if (_screenshotGuardActive) {
      unawaited(ScreenshotGuard.disable(_onSecurityEvent));
    }
    super.dispose();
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
      if (event == 'protection_failed' && _screenshotGuardActive) {
        _screenshotGuardActive = false;
        unawaited(ScreenshotGuard.disable(_onSecurityEvent));
      }
      _hidePrivateKey();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            event == 'protection_failed'
                ? CitizenWalletApp.text("walletKeyProtection")
                : event == 'screenshot_taken'
                    ? CitizenWalletApp.text("walletKeyScreenshot")
                    : CitizenWalletApp.text("walletKeyRecording"),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (state == AppLifecycleState.inactive && !_privateKeyVisible) return;
    _hidePrivateKey();
  }

  void _hidePrivateKey() {
    _securityEpoch++;
    _dismissPrivateKeyCode();
    if (!_privateKeyVisible) return;
    setState(() {
      _privateKeyVisible = false;
      _privateKey = null;
    });
  }

  void _dismissPrivateKeyCode() {
    final route = _privateKeyCodeRoute;
    _privateKeyCodeRoute = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  Future<void> _showPrivateKeyCode() async {
    final privateKey = _privateKey;
    if (privateKey == null ||
        !_privateKeyVisible ||
        !_screenshotGuardActive ||
        !ScreenshotGuard.canDisplaySensitiveContent ||
        _privateKeyCodeRoute != null) {
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: false,
      builder: (context) {
        final size = (MediaQuery.sizeOf(context).height * .55)
            .clamp(120.0, 240.0)
            .toDouble();
        return AlertDialog(
          scrollable: true,
          title: Text(CitizenWalletApp.text("walletPrivateKeyCode")),
          content: SizedBox.square(
            dimension: size,
            child: ColoredBox(
              color: Colors.white,
              child: WalletQrImage(data: 'citizen-private-key:v1:$privateKey'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => navigator.pop(),
              child: Text(MaterialLocalizations.of(context).closeButtonLabel),
            ),
          ],
        );
      },
    );
    _privateKeyCodeRoute = route;
    await navigator.push(route);
    await route.completed;
    if (identical(_privateKeyCodeRoute, route)) _privateKeyCodeRoute = null;
  }

  Future<void> _revealPrivateKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("walletViewPrivateKey")),
        content: Text(CitizenWalletApp.text("anyoneWhoObtainsThis110")),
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
    if (confirmed != true || !mounted) return;
    try {
      final epoch = _securityEpoch;
      // 确认原生保护成功后才进行私钥派生和页面展示。 / After confirming that the native protection is successful, the private key derivation and page display can be carried out.
      await _enableScreenshotGuard();
      if (!mounted ||
          !_screenshotGuardActive ||
          !ScreenshotGuard.canDisplaySensitiveContent ||
          epoch != _securityEpoch) {
        return;
      }
      final key = await _walletManager.getAccountPrivateKey(
        widget.account.accountId,
      );
      // 派生期间若保护失效，丢弃这次结果而不是重新显示私钥。 / If the protection fails during the derivation period, discard the result instead of re-displaying the private key.
      if (!mounted ||
          !_screenshotGuardActive ||
          !ScreenshotGuard.canDisplaySensitiveContent ||
          epoch != _securityEpoch) {
        return;
      }
      setState(() {
        _privateKey = key;
        _privateKeyVisible = true;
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

  Future<void> _renameAccount() async {
    final controller = TextEditingController(text: _accountName);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("uiRenameAccount")),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: WalletManager.maxAccountNameLength,
          decoration: InputDecoration(
            hintText: CitizenWalletApp.text("walletNameHint"),
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(CitizenWalletApp.text("取消")),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(CitizenWalletApp.text("确定")),
          ),
        ],
      ),
    );
    if (newName == null || newName.trim().isEmpty) return;
    try {
      await _walletManager.renameAccount(widget.account.accountId, newName);
      if (!mounted) return;
      setState(() => _accountName = newName.trim());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(CitizenWalletApp.text("uiRenameFailed", {'arg0': e}))));
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("deleteAccount")),
        content: Text(
          CitizenWalletApp.text(
              "walletAccountDeletion", {'arg0': _accountName}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(CitizenWalletApp.text("取消")),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: Text(CitizenWalletApp.text("删除")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _walletManager.deleteAccount(widget.account.accountId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(CitizenWalletApp.text("uiDeleteFailed", {'arg0': e}))));
    }
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content:
            Text(CitizenWalletApp.text("walletCopiedValue", {'arg0': label})),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _showWalletQr() {
    // 与钱包详情页账户列表共用同一份弹窗与载荷,禁止各造一份。 / Share the same pop-up window and load with the account list on the wallet details page, and it is forbidden to create one for each.
    showWalletQrDialog(
      context,
      accountId: widget.account.accountId,
      accountName: _accountName,
      cc58Address: widget.account.cc58Address,
    );
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final account = widget.account;
    return Scaffold(
      appBar: AppBar(
          title: Text(CitizenWalletApp.text("accountDetails")),
          centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 头部 / Head
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 账户名可点击改名（编辑图标示意）。 / The account name can be renamed by clicking (edit the icon).
                      Semantics(
                        button: true,
                        label: CitizenWalletApp.text("uiRenameAccount"),
                        onTap: _renameAccount,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _renameAccount,
                            borderRadius: BorderRadius.circular(
                              AppTheme.radiusSm,
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _accountName,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 15,
                                    color: Colors.white70,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.walletName,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withAlpha(200),
                        ),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: CitizenWalletApp.text("walletAccountQr"),
                  child: IconButton(
                    tooltip: CitizenWalletApp.text("walletAccountQr"),
                    onPressed: _showWalletQr,
                    icon: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(30),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.qr_code_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // 公开信息 + 私钥（默认隐藏，验证后显示该账户 child mini-secret） / Public information + private key (hidden by default, and the account child mini-secret is displayed after verification)
          Container(
            decoration: AppTheme.cardDecoration(radius: AppTheme.radiusLg),
            child: Column(
              children: [
                _infoTile(
                    CitizenWalletApp.text("walletAccountIdentifier"),
                    CitizenWalletApp.text("walletComputerLabel"),
                    account.accountId),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _infoTile(
                    CitizenWalletApp.text("walletAddress"),
                    CitizenWalletApp.text("walletHumanLabel"),
                    account.cc58Address),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _buildPrivateKeyTile(),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (account.accountIndex != 0)
            OutlinedButton.icon(
              onPressed: _confirmDeleteAccount,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger,
                side: const BorderSide(color: AppTheme.danger),
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(CitizenWalletApp.text("walletDeleteAccount")),
            ),
        ],
      ),
    );
  }

  Widget _buildPrivateKeyTile() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: CitizenWalletApp.text("walletPrivateKey"),
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              children: [
                // 与账户标识、账户地址的括号副标题使用同一视觉层级。 / Use the same visual hierarchy as the parenthesis subtitle of the account identification and account address.
                TextSpan(
                  text: CitizenWalletApp.text("walletPrivateLabel"),
                  style: TextStyle(
                    fontSize: 10,
                    color: AppTheme.textTertiary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (!_privateKeyVisible)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _revealPrivateKey,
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
                        CitizenWalletApp.text("walletRevealKey"),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _privateKey ?? CitizenWalletApp.text("walletNoData"),
                    style: const TextStyle(
                      fontSize: 13,
                      fontFamily: 'monospace',
                      color: AppTheme.textPrimary,
                      height: 1.6,
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      onPressed: _showPrivateKeyCode,
                      tooltip: CitizenWalletApp.text("walletPrivateKeyCode"),
                      icon: const Icon(Icons.qr_code_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    CitizenWalletApp.text("walletPrivateKeyCodeWarning"),
                    style: TextStyle(
                      color: AppTheme.danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _hidePrivateKey,
                  icon: const Icon(Icons.visibility_off_rounded, size: 16),
                  label: Text(CitizenWalletApp.text("walletHide")),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoTile(String label, String subLabel, String value) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主标签 + 括号副标签:副标签缩小减淡,与主标签形成差异。 / Main label + parenthesis secondary label: The secondary label is reduced and diluted, forming a difference from the main label.
          Text.rich(
            TextSpan(
              text: label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
              children: [
                TextSpan(
                  text: subLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTheme.textTertiary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    color: AppTheme.textPrimary,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: AppTheme.primaryLight,
                ),
                onPressed: () => _copy(value, label),
                tooltip: CitizenWalletApp.text("walletCopy"),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
