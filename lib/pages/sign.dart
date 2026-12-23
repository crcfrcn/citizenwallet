// 登录与业务签名共用受保护的离线审阅、倒计时和回签页面。
import 'dart:async';
import 'package:citizen_protocol/review.dart' show ReviewEntry;
import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/protocol/qr.dart' show QrActions;
import 'package:citizenwallet/signing/login.dart';
import 'package:citizenwallet/signing/qr.dart';
import 'package:citizenwallet/signing/service.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:flutter/material.dart';

class OfflineSignPage extends StatefulWidget {
  const OfflineSignPage({
    super.key,
    required this.account,
    required this.raw,
  });

  /// 签名主体账户（由 ScanPage 按 QR 的 signerPublicKey 定位后传入）。 / Signature main account (incoming after being located by ScanPage by QR's signerPublicKey).
  final Account account;
  final String raw;

  @override
  State<OfflineSignPage> createState() => _OfflineSignPageState();
}

class _OfflineSignPageState extends State<OfflineSignPage> with WidgetsBindingObserver {
  final OfflineSignService _offlineSignService = OfflineSignService();
  Timer? _timer;
  bool _signing = false;
  SignRequestEnvelope? _request;
  SignResponseEnvelope? _response;
  OfflineSignVerification? _verification;
  String? _parseError;
  int _remainingSeconds = 0;
  bool _screenshotGuardActive = false;
  int _securityEpoch = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_prepareRequest());
  }

  Future<void> _prepareRequest() async {
    try {
      // 签名请求及响应二维码仅在平台保护就绪后才进入页面状态。 / The signature request and response QR code will only enter the page state after the platform protection is ready.
      await ScreenshotGuard.enable(_onSecurityEvent);
      if (!mounted) {
        await ScreenshotGuard.disable(_onSecurityEvent);
        return;
      }
      _screenshotGuardActive = true;
    } catch (_) {
      if (mounted) {
        setState(() =>
            _parseError = CitizenWalletApp.text("walletSigningProtection"));
      }
      return;
    }
    if (_parseError == null && ScreenshotGuard.canDisplaySensitiveContent) {
      _parseRequest(widget.raw);
    } else {
      _onSecurityEvent('protection_failed');
    }
  }

  void _onSecurityEvent(String event) {
    if (!mounted ||
        (event != 'screenshot_taken' &&
            event != 'screen_recording_started' &&
            event != 'protection_failed')) {
      return;
    }
    _securityEpoch++;
    _timer?.cancel();
    setState(() {
      _request = null;
      _response = null;
      _verification = null;
      _parseError = CitizenWalletApp.text("walletSigningCapture");
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_screenshotGuardActive) {
      unawaited(ScreenshotGuard.disable(_onSecurityEvent));
    }
    super.dispose();
  }

  int _secondsLeft(SignRequestEnvelope request) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final left = (request.expiresAt ?? 0) - now;
    return left > 0 ? left : 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshTime();
  }

  void _refreshTime() {
    final request = _request;
    if (!mounted || request == null || _response != null) return;
    final left = _secondsLeft(request);
    if (left == 0) _timer?.cancel();
    if (left != _remainingSeconds) setState(() => _remainingSeconds = left);
  }

  void _parseRequest(String raw) {
    try {
      final request = _offlineSignService.parseRequest(raw);
      final verification = request.body.action == QrActions.login
          ? loginReview(request, accountId: widget.account.accountId)
          : _offlineSignService.verifyPayload(request, accountId: widget.account.accountId);
      if (!mounted) return;
      setState(() {
        _request = request;
        _verification = verification;
        _remainingSeconds = _secondsLeft(request);
      });
      if (verification.canSign && _remainingSeconds > 0) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshTime());
      }
    } on LoginQrException catch (e) {
      if (mounted) setState(() => _parseError = e.message);
    } on QrSignException catch (e) {
      if (!mounted) return;
      setState(() => _parseError = e.message);
    } on FormatException {
      setState(() => _parseError = CitizenWalletApp.text('walletSigningRefused'));
    }
  }

  Future<SignResponseEnvelope> _signLogin(SignRequestEnvelope request) async {
    final account = widget.account.accountId;
    // 登录沿用专用原文和登录请求防重放，不能再次走普通交易签署。
    final message = buildSignMessage(request, account);
    final result = await WalletManager().signUtf8ForAccount(account, message);
    if (isLoginSignRequestExpired(request)) {
      throw const LoginQrException('登录请求已过期，请重新扫描');
    }
    return buildLoginSignResponse(request: request,
        signerPublicKey: result.signerPublicKey, signatureHex: result.signatureHex);
  }

  Future<void> _signRequest() async {
    final request = _request;
    // 同一个已扫描请求只允许进入一次密钥签名：签名进行中或 / The same scanned request is only allowed to enter the key signature once: the signature is in progress or
    // 已生成响应二维码时直接返回，不叠加任何确认签名。 / When the response QR code has been generated, it will be returned directly without superimposing any confirmation signature.
    if (request == null ||
        _verification?.canSign != true ||
        _signing ||
        _response != null ||
        !_screenshotGuardActive ||
        !ScreenshotGuard.canDisplaySensitiveContent) {
      return;
    }
    final epoch = _securityEpoch;
    if (_secondsLeft(request) <= 0) {
      _refreshTime();
      return;
    }

    setState(() {
      _signing = true;
    });
    try {
      final response = request.body.action == QrActions.login
          ? await _signLogin(request)
          : await _offlineSignService.signParsedRequest(
              accountId: widget.account.accountId, request: request);

      if (!mounted ||
          epoch != _securityEpoch ||
          !ScreenshotGuard.canDisplaySensitiveContent) {
        return;
      }
      setState(() {
        _timer?.cancel();
        _response = response;
      });
    } on OfflineSignException catch (e) {
      if (!mounted || epoch != _securityEpoch) return;
      await _showError(CitizenWalletApp.text("walletOfflineFailed"), e.message);
    } on WalletAuthException catch (e) {
      if (!mounted || epoch != _securityEpoch) return;
      await _showError(CitizenWalletApp.text("authenticationTitle"), e.message);
    } on LoginQrException catch (e) {
      if (!mounted || epoch != _securityEpoch) return;
      await _showError(CitizenWalletApp.text("walletOfflineFailed"), e.message);
    } catch (_) {
      if (!mounted || epoch != _securityEpoch) return;
      await _showError(CitizenWalletApp.text("walletOfflineFailed"),
          CitizenWalletApp.text("walletSigningRefused"));
    } finally {
      if (mounted) {
        setState(() {
          _signing = false;
        });
      }
    }
  }

  Future<void> _showError(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(CitizenWalletApp.text("确定")),
          ),
        ],
      ),
    );
  }

  Widget _notice(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.bannerDecoration(color),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(
              color: color, fontSize: 14, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  // 字段值、角色和顺序均来自同一次审阅。窄屏和大字改为上下排布。
  Widget _fields(Iterable<ReviewEntry> entries) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: AppTheme.cardDecoration(),
      child: LayoutBuilder(builder: (context, bounds) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stacked = bounds.maxWidth < 280 || scale > 1.3;
        final labelWidth = (bounds.maxWidth * .36).clamp(96.0, 160.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in entries)
              Padding(
                key: ValueKey(entry.key),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _field(entry, stacked, labelWidth),
              ),
          ],
        );
      }),
    );
  }

  Widget _field(ReviewEntry entry, bool stacked, double width) {
    final label = Text(entry.label, style: const TextStyle(
        color: AppTheme.textSecondary, fontWeight: FontWeight.w500, fontSize: 13));
    final value = Text(entry.value, style: const TextStyle(
        color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 14));
    if (stacked) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [label, const SizedBox(height: 4), value]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: width, child: label),
        const SizedBox(width: 12),
        Expanded(child: value),
      ],
    );
  }

  Widget _review(SignRequestEnvelope request, OfflineSignVerification review) {
    final expired = _remainingSeconds == 0;
    final allowed = review.canSign && !expired && review.entries.isNotEmpty;
    final upgrade = review.canSign && review.decoded == null;
    final login = request.body.action == QrActions.login;
    final status = expired
        ? CitizenWalletApp.text('reviewThisSigningRequestHas407')
        : !allowed
            ? review.rejectReason ?? CitizenWalletApp.text('walletSigningRefused')
            : CitizenWalletApp.text(upgrade ? 'walletUpgradeReady' : 'walletSigningReady');
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _notice(status, allowed ? AppTheme.success : AppTheme.danger,
                  allowed ? Icons.verified_rounded : Icons.error_outline),
              if (review.canSign) ...[
                const SizedBox(height: 12),
                _fields(review.entries),
                if (upgrade) ...[
                  const SizedBox(height: 12),
                  Text(CitizenWalletApp.text('walletUpgradeDigest')),
                  Text(CitizenWalletApp.text('walletUpgradeWarning')),
                ],
                if (request.body.action == QrActions.closeOffbank) ...[
                  const SizedBox(height: 12),
                  const Text('销户最终确认后清除本行该钱包的账户数据，不影响其他清算行。'),
                ],
              ],
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(children: [
            if (allowed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(CitizenWalletApp.text('signingSecondsLeft',
                    {'seconds': _remainingSeconds}), textAlign: TextAlign.center),
              ),
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: _signing ? null : () => Navigator.of(context).pop(),
                child: Text(allowed ? MaterialLocalizations.of(context).cancelButtonLabel
                    : CitizenWalletApp.text('walletBack')),
              )),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(
                onPressed: allowed && !_signing ? _signRequest : null,
                child: _signing
                    ? const SizedBox.square(dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(CitizenWalletApp.text(login ? 'walletLoginConfirm' : 'confirmSignature'),
                        textAlign: TextAlign.center),
              )),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _responseView(SignResponseEnvelope response, OfflineSignVerification review) {
    // 仅复用已核对的账户及操作信息，不从回签重新解码业务参数。
    final rows = review.entries.where((e) =>
        e.key == 'action_type' || e.key == 'signer_public_key' || e.key == 'system');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _notice(CitizenWalletApp.text('walletSigningComplete'),
            AppTheme.success, Icons.check_circle_rounded),
        const SizedBox(height: 16),
        Center(child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
          child: AnimatedSigningQr(data: response.toRawJson()),
        )),
        const SizedBox(height: 16),
        _fields(rows),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(CitizenWalletApp.text('done')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final error = _parseError;
    final request = _request;
    final review = _verification;
    final response = _response;
    return Scaffold(
      appBar: AppBar(title: Text(CitizenWalletApp.text('扫码签名')), centerTitle: true),
      body: SafeArea(
        child: error != null
            ? ListView(padding: const EdgeInsets.all(16), children: [
                _notice(error, AppTheme.danger, Icons.error_outline),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.of(context).pop(),
                    child: Text(CitizenWalletApp.text('walletBack'))),
              ])
            : request == null || review == null
                ? const Center(child: CircularProgressIndicator())
                : response == null ? _review(request, review) : _responseView(response, review),
      ),
    );
  }
}
