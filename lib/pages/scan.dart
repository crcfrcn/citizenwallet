// 扫描相机或相册二维码，仅接受当前钱包所属账户的签名请求。 / Scan the QR code of the camera or album, and only accept the signature request of the account to which the current wallet belongs.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:citizenwallet/scanner/scanner.dart';
import 'package:image_picker/image_picker.dart';

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/sign.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/sign.dart';

import 'package:citizenwallet/pages/qr.dart';

/// 本钱包扫码签名页面（对准框 + 相册 + 手电筒）。 / This wallet scans the code to sign the page (aligning box + album + flashlight).
///
/// 只扫本钱包（widget.wallet）账户的签名请求：按 QR 的 signerPublicKey 定位账户， / Only scan the signature request of this wallet (widget.wallet) account: locate the account by QR's signerPublicKey,
/// 账户不属于本钱包（masterId 不符）或本设备无此账户，一律拒绝并提示。 / If the account does not belong to this wallet (masterId does not match) or this account does not have on this device, it will be rejected and prompted.

/// 扫码作用域谓词(纯函数,可单测):账户 masterId 与本钱包 masterId 一致才允许签名。 / Scanning scope predicate (pure function, can be tested alone): signature is allowed only when the account masterId is consistent with the masterId of this wallet.
bool accountBelongsToWallet(String accountMasterId, String walletMasterId) =>
    accountMasterId == walletMasterId;

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.wallet, this.scannerController});

  /// 只扫本钱包账户的签名请求;跨钱包(账户不属于本钱包)一律拒绝。 / Only scan the signature request of this wallet account; cross-wallet (the account does not belong to this wallet) will be rejected.
  final Wallet wallet;

  /// 扫码设备测试注入；产品运行统一使用共享 Flutter 扫码适配器。 / Scanning device test injection; the product runs using the shared Flutter scanning adapter uniformly.
  final ScannerController? scannerController;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  late final ScannerController _controller =
      widget.scannerController ?? ScannerController();
  final WalletManager _walletManager = WalletManager();
  bool _handled = false;
  NativeQrTransport? _transport;
  int _progress = 0;
  bool _torchOn = false;
  bool _closing = false;

  bool get _ownsController => widget.scannerController == null;

  @override
  void dispose() {
    _transport?.close();
    if (_ownsController) {
      unawaited(_controller.dispose());
    }
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    try {
      await _controller.toggleTorch();
      if (!mounted) return;
      setState(() => _torchOn = !_torchOn);
    } on ScannerFailure catch (failure) {
      _showScannerFailure(failure);
    }
  }

  Future<void> _scanFromGallery() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;
    try {
      final raw = await _controller.scanImage(image.path);
      await _handleCode(raw);
    } on ScannerFailure catch (failure) {
      _showScannerFailure(failure);
    }
  }

  /// 单次解析签名请求信封;非签名请求返回 null。 / Single parsing signature request envelopes; non-signature requests return null.
  SignRequestBody? _parseSignRequest(String raw) {
    try {
      final env = QrEnvelope.parse(raw);
      final body = env.body;
      if (env.kind == QrKind.signRequest && body is SignRequestBody) {
        return body;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _handleCode(String raw) async {
    if (_handled) return;
    if (raw.toLowerCase().startsWith('ur:')) {
      try {
        final received = (_transport ??= NativeQrTransport.decoder()).next(raw);
        if (mounted) setState(() => _progress = received.progress);
        if (!received.complete) {
          _controller.resetDetection();
          return;
        }
        raw = received.text;
        _transport!.close();
        _transport = null;
      } on Object {
        _controller.resetDetection();
        return;
      }
    }
    _handled = true;
    try {
      await _controller.stop();
    } on ScannerFailure catch (failure) {
      _handled = false;
      _controller.resetDetection();
      _showScannerFailure(failure);
      return;
    }
    if (!mounted) return;

    // 只解析一次:signerPublicKey(目标账户)与 action(登录/普通)同源取自 body, / Analyze only once: signerPublicKey (target account) and action (login/ordinary) from the same source taken from body,
    // 避免两套解析逻辑漂移。 / Avoid two sets of analysis logic drift.
    final body = _parseSignRequest(raw);
    if (body == null) {
      await _showErrorAndResume(CitizenWalletApp.text("walletScanInvalid"));
      return;
    }

    final Account? account;
    if (QrActions.isSelfAccountDomainAction(body.action) &&
        body.signerPublicKeyBytes.isEmpty) {
      // 注册局占号/换绑:b.u 留空,由用户从本钱包账户中自选一个绑定到该 CID。 / Registry account number/change binding: b.u leave blank, and the user chooses one from this wallet account to bind to the CID.
      account = await _pickBindingAccount();
      if (!mounted) return;
      if (account == null) {
        // 用户取消选择,恢复扫描。 / The user cancels the selection and resumes the scan.
        _handled = false;
        _controller.resetDetection();
        await _controller.start();
        return;
      }
    } else {
      account = await _walletManager.getAccountByAccountId(
        body.signerPublicKeyHex,
      );
      if (!mounted) return;
      if (account == null) {
        await _showErrorAndResume(CitizenWalletApp.text("walletSignerMissing"));
        return;
      }
      if (!accountBelongsToWallet(account.masterId, widget.wallet.masterId)) {
        await _showErrorAndResume(
          CitizenWalletApp.text(
              "walletSignerMismatch", {'arg0': widget.wallet.walletName}),
        );
        return;
      }
    }

    final walletName = widget.wallet.walletName;
    final signingAccount =
        account; // 上方两支均已对 null 提前 return,此处必非空。 / The above two have been returned to null in advance, and it must not be empty here.

    final isLogin = body.action == QrActions.login;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => isLogin
            ? LoginSignPage(
                account: signingAccount,
                walletName: walletName,
                raw: raw,
              )
            : OfflineSignPage(
                account: signingAccount,
                walletName: walletName,
                raw: raw,
              ),
      ),
    );

    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  /// 占号/换绑:从本钱包账户中选一个绑定到该 CID(占即绑一账户)。返回 null=取消。 / Occupy number/change binding: Choose one from this wallet account and bind it to the CID (occupy that is, bind an account). Return null=cancel.
  Future<Account?> _pickBindingAccount() async {
    final accounts = await _walletManager.getAccounts(widget.wallet.masterId);
    if (!mounted) return null;
    if (accounts.isEmpty) {
      await _showErrorAndResume(
          CitizenWalletApp.text("walletBindingUnavailable"));
      return null;
    }
    return showModalBottomSheet<Account>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                CitizenWalletApp.text("uiSelectTheAccountTo"),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            for (final account in accounts)
              ListTile(
                title: Text(account.accountName),
                subtitle: Text(_shortAccountId(account.accountId)),
                onTap: () => Navigator.of(sheetContext).pop(account),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  String _shortAccountId(String accountId) => accountId.length <= 14
      ? accountId
      : '${accountId.substring(0, 8)}…${accountId.substring(accountId.length - 6)}';

  Future<void> _showErrorAndResume(String message) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("walletCannotSign")),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(CitizenWalletApp.text("scanAgain")),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _handled = false;
    _controller.resetDetection();
    try {
      await _controller.start();
    } on ScannerFailure catch (failure) {
      _showScannerFailure(failure);
    }
  }

  void _showScannerFailure(ScannerFailure failure) {
    if (!mounted || _closing) return;
    final message = failure.kind == ScannerFailureKind.noQrCode
        ? CitizenWalletApp.text("walletQrMissing")
        : failure.message;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(CitizenWalletApp.text("扫码签名")),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScannerView(
                  controller: _controller,
                  onRawValue: (raw) => unawaited(_handleCode(raw)),
                  onFailure: _showScannerFailure,
                ),
                CustomPaint(
                  painter: ScanOverlayPainter(
                    scanBoxSize: scanBoxSize,
                    offsetY: scanBoxOffsetY,
                  ),
                  child: const SizedBox.expand(),
                ),
                Center(
                  child: Transform.translate(
                    offset: const Offset(0, scanBoxOffsetY),
                    child: SizedBox(
                      width: scanBoxSize,
                      height: scanBoxSize,
                      child: CustomPaint(painter: ScanCornerPainter()),
                    ),
                  ),
                ),
                Center(
                  child: Transform.translate(
                    offset: const Offset(
                      0,
                      scanBoxOffsetY + scanBoxSize / 2 + 28,
                    ),
                    child: Text(
                      CitizenWalletApp.text("walletScanRequest",
                          {'arg0': widget.wallet.walletName}),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 14,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.only(
                      bottom: 48,
                      left: 48,
                      right: 48,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard.withAlpha(200),
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      border: Border.all(color: AppTheme.border.withAlpha(80)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildToolButton(
                          icon: Icons.photo_library_outlined,
                          label: CitizenWalletApp.text("gallery"),
                          onTap: _scanFromGallery,
                          active: false,
                        ),
                        Container(width: 1, height: 32, color: AppTheme.border),
                        _buildToolButton(
                          icon: _torchOn
                              ? Icons.flashlight_on_rounded
                              : Icons.flashlight_off_outlined,
                          label: _torchOn
                              ? CitizenWalletApp.text("关闭")
                              : CitizenWalletApp.text("flashlight"),
                          onTap: _toggleTorch,
                          active: _torchOn,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 与展示侧时间采用相同的底部说明位置，进度不叠加到摄像画面。 / The same bottom description position is used as the display side time, and the progress is not superimposed on the camera screen.
          SafeArea(
            top: false,
            child: SizedBox(
              height: 32,
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _progress > 0 && _progress < 100
                        ? CitizenWalletApp.text(
                            "walletReceivingRequest", {'arg0': _progress})
                        : '',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool active,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 26, color: active ? AppTheme.gold : Colors.white),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: active ? AppTheme.gold : Colors.white70,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
