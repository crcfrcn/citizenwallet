// 扫描相机或相册二维码，仅接受当前钱包所属账户的签名请求。 / Scan the QR code of the camera or album, and only accept the signature request of the account to which the current wallet belongs.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:citizenwallet/scanner/scanner.dart';
import 'package:image_picker/image_picker.dart';

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/sign.dart';
import 'package:citizenwallet/signing/qr.dart' show QrSignException, QrSigner;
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
  final QrSigner _signer = QrSigner();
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

  Future<void> _handleCode(String raw) async {
    if (_handled) return;
    if (raw.toLowerCase().startsWith('ur:')) {
      try {
        final received = (_transport ??= NativeQrTransport.decoder()).next(raw);
        if (!received.complete) {
          if (mounted && _progress != received.progress) {
            setState(() => _progress = received.progress);
          }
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
    if (mounted && _progress != 0) setState(() => _progress = 0);
    try {
      await _controller.stop();
    } on ScannerFailure catch (failure) {
      _handled = false;
      _controller.resetDetection();
      _showScannerFailure(failure);
      return;
    }
    if (!mounted) return;

    final SignRequestBody body;
    try {
      body = _signer.parseRequest(raw).body;
    } on QrSignException catch (error) {
      await _showErrorAndResume(error.message);
      return;
    }

    final Account? foundAccount;
    try {
      foundAccount = await _walletManager.getAccountByAccountId(
        body.signerPublicKeyHex,
      );
    } on Object {
      if (mounted) await _showErrorAndResume('无法读取本机签名账户，请重试');
      return;
    }
    if (!mounted) return;
    final account = foundAccount;
    if (account == null) {
      await _showErrorAndResume(CitizenWalletApp.text("walletSignerMissing"));
      return;
    }
    if (!accountBelongsToWallet(account.masterId, widget.wallet.masterId)) {
      await _showErrorAndResume(
        CitizenWalletApp.text(
          "walletSignerMismatch",
          {'arg0': widget.wallet.walletName},
        ),
      );
      return;
    }

    final walletName = widget.wallet.walletName;

    final isLogin = body.action == QrActions.login;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => isLogin
            ? LoginSignPage(
                account: account,
                walletName: walletName,
                raw: raw,
              )
            : OfflineSignPage(
                account: account,
                walletName: walletName,
                raw: raw,
              ),
      ),
    );

    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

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
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final safe = MediaQuery.paddingOf(context);
    final guide = Text(
      CitizenWalletApp.text(
        "walletScanRequest",
        {'arg0': widget.wallet.walletName},
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white60,
        fontSize: 14,
        letterSpacing: 0.3,
      ),
    );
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final toolWidth =
                    ((constraints.maxWidth - safe.horizontal) * 0.4)
                        .clamp(0.0, 280.0)
                        .toDouble();
                return Stack(
                  children: [
                    Positioned.fill(
                      left: landscape ? safe.left : 0,
                      right: landscape ? safe.right + toolWidth + 16 : 0,
                      bottom: landscape ? safe.bottom : 0,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // 旋转只更新布局，保留同一相机与分片接收会话。
                          ScannerView(
                            controller: _controller,
                            onRawValue: (raw) => unawaited(_handleCode(raw)),
                            onFailure: _showScannerFailure,
                          ),
                          if (landscape)
                            Column(
                              children: [
                                Expanded(child: _frame(landscape)),
                                ColoredBox(
                                  color: Colors.black,
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: guide,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            _frame(landscape, guide: guide),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 0,
                      bottom: landscape ? safe.bottom : 0,
                      left: landscape ? null : 0,
                      right: landscape ? safe.right : 0,
                      width: landscape ? toolWidth : null,
                      child: _tools(landscape),
                    ),
                  ],
                );
              },
            ),
          ),
          // 竖屏保留原底部留白，维持扫码框和工具卡片的位置。
          if (!landscape)
            const SafeArea(top: false, child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _frame(bool landscape, {Widget? guide}) => LayoutBuilder(
        builder: (context, constraints) {
          final size = landscape
              ? (constraints.biggest.shortestSide - 16)
                  .clamp(0.0, scanBoxSize)
                  .toDouble()
              : scanBoxSize;
          final offset = landscape ? 0.0 : scanBoxOffsetY;
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: ScanOverlayPainter(scanBoxSize: size, offsetY: offset),
              ),
              Center(
                child: Transform.translate(
                  offset: Offset(0, offset),
                  child: SizedBox.square(
                    dimension: size,
                    child: CustomPaint(painter: ScanCornerPainter()),
                  ),
                ),
              ),
              if (guide != null)
                Center(
                  child: Transform.translate(
                    offset: Offset(0, offset + size / 2 + 28),
                    child: guide,
                  ),
                ),
            ],
          );
        },
      );

  Widget _tools(bool landscape) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: landscape
              ? const EdgeInsets.only(bottom: 12)
              : const EdgeInsets.fromLTRB(48, 0, 48, 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_progress > 0 && _progress < 100)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      CitizenWalletApp.text(
                        'receivingQrCode',
                        {'arg0': _progress.toString()},
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                  ),
                ),
              _buildTools(landscape),
            ],
          ),
        ),
      );

  Widget _buildTools(bool landscape) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
              landscape: landscape,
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
              landscape: landscape,
            ),
          ],
        ),
      );

  Widget _buildToolButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool active,
    required bool landscape,
  }) {
    final button = GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 26, color: active ? AppTheme.gold : Colors.white),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: landscape ? TextAlign.center : null,
            style: TextStyle(
              color: active ? AppTheme.gold : Colors.white70,
              fontSize: 12,
              height: landscape ? 20 / 14 : null,
              fontWeight: landscape ? FontWeight.w400 : null,
              letterSpacing: landscape ? 0.25 : null,
            ),
          ),
        ],
      ),
    );
    return landscape ? Expanded(child: button) : button;
  }
}
