// 展示钱包手册，以密钥关系图解释派生过程和公开与保密边界。 / Display the wallet manual and explain the derived process and the boundaries of disclosure and confidentiality with the key relationship diagram.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:flutter/material.dart';

import 'package:citizenwallet/pages/theme.dart';

/// 公民钱包产品手册。第一部分用密钥地图解释单向派生与公开边界。 / CitizenWallet product brochure. The first part uses a key map to explain one-way derivation and public boundaries.
class ProductManualPage extends StatelessWidget {
  const ProductManualPage({super.key});

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(CitizenWalletApp.text("productManual")),
        centerTitle: true,
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Icon(Icons.bookmark_border_rounded),
          ),
        ],
      ),
      body: ListView(
        key: const Key('product-manual-scroll'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
        children: const [
          _ManualHero(),
          SizedBox(height: 16),
          _KeyMap(),
          SizedBox(height: 16),
          _BackupNotice(),
        ],
      ),
    );
  }
}

class _ManualHero extends StatelessWidget {
  const _ManualHero();

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF17243A), Color(0xFF101B2D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: const Color(0xFF29486D)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(70),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            CitizenWalletApp.text("walletLayersTitle"),
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 24,
              height: 1.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 8),
          Divider(color: AppTheme.border),
          SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: AppTheme.accent,
                size: 22,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  CitizenWalletApp.text("walletOneWayDerivation"),
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeyMap extends StatelessWidget {
  const _KeyMap();

  List<_KeyStep> get _steps => <_KeyStep>[
        _KeyStep(
          title: CitizenWalletApp.text("walletRecoveryPhrase"),
          subtitle: CitizenWalletApp.text("walletRootBackup"),
          icon: Icons.menu_book_rounded,
          secret: true,
          left: true,
        ),
        _KeyStep(
          title: CitizenWalletApp.text("walletSeed"),
          subtitle: CitizenWalletApp.text("walletMasterSeed"),
          icon: Icons.spa_outlined,
          secret: true,
          left: false,
        ),
        _KeyStep(
          title: CitizenWalletApp.text("walletPrivateKey"),
          subtitle: CitizenWalletApp.text("walletHardDerivation"),
          detail: '//0   //1   //2   …',
          icon: Icons.key_rounded,
          secret: true,
          left: true,
        ),
        _KeyStep(
          title: CitizenWalletApp.text("walletPublicKey"),
          subtitle: CitizenWalletApp.text("walletSignatureVerification"),
          icon: Icons.verified_user_outlined,
          secret: false,
          left: false,
        ),
        _KeyStep(
          title: CitizenWalletApp.text("walletAddress"),
          subtitle: CitizenWalletApp.text("walletAddressEncoding"),
          icon: Icons.qr_code_2_rounded,
          secret: false,
          left: true,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final steps = _steps;
    return Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: Container(
              width: 2,
              margin: const EdgeInsets.symmetric(vertical: 44),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Colors.transparent,
                    AppTheme.primaryLight,
                    AppTheme.accent,
                    Colors.transparent,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withAlpha(140),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
        Column(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              _KeyStepRow(step: steps[i]),
              // 保密/公开的分界:上一步仍是 secret、下一步已公开时插入分界线。 / Confidential/public boundary: insert the dividing line when the previous step is still secret, and the next step is made public.
              // 判据取自 _steps 的 secret 字段本身,不写死索引 —— / The judgment is taken from the secret field itself of _steps, and the dead index is not written--
              // 日后增删步骤或调整顺序,分界线自动跟着走。 / In the future, if you add or delete steps or adjust the order, the dividing line will automatically follow.
              if (i != steps.length - 1 &&
                  steps[i].secret &&
                  !steps[i + 1].secret)
                const _SecrecyBoundary()
              else if (i != steps.length - 1)
                const SizedBox(height: 10),
            ],
          ],
        ),
      ],
    );
  }
}

/// 保密区与公开区的分界:一条横虚线，上方右对齐「以上保密」、下方左对齐「以下公开」。 / The boundary between the confidential area and the public area: a horizontal dotted line, the upper right alignment is "confidential above", and the lower left alignment is "public below".
///
/// 两个标签错开对齐，避免在窄屏上挤到一起。配色沿用步骤卡的语义色： / The two labels are staggered and aligned to avoid crowding together on the narrow screen. The color matching follows the semantic color of the step card:
/// 保密系 [AppTheme.gold]、公开系 [AppTheme.accent]。 / Confidentiality Department [AppTheme.gold], Public Department [AppTheme.accent].
class _SecrecyBoundary extends StatelessWidget {
  const _SecrecyBoundary();

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              CitizenWalletApp.text("walletSecretAbove"),
              style: TextStyle(
                color: AppTheme.gold,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          SizedBox(height: 4),
          CustomPaint(
            painter: _DashedLinePainter(color: AppTheme.border),
            size: Size(double.infinity, 1),
          ),
          SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              CitizenWalletApp.text("walletPublicBelow"),
              style: TextStyle(
                color: AppTheme.accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 横向虚线。Flutter 没有内置虚线 Divider，用画笔按 dash/gap 步进绘制。 / Horizontal dotted line. Flutter does not have a built-in dotted line Divider. Use a brush to draw according to dash/gap steps.
class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  static const double _dash = 5;
  static const double _gap = 4;
  static const double _strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _strokeWidth;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += _dash + _gap) {
      // 末段可能不足一个 dash，收敛到右边界，避免越界绘制。 / The last section may be less than one dash, converging to the right boundary to avoid cross-border drawing.
      final end = (x + _dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _KeyStepRow extends StatelessWidget {
  const _KeyStepRow({required this.step});

  final _KeyStep step;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final accent = step.secret ? AppTheme.gold : AppTheme.accent;
    final card = _StepCard(step: step, accent: accent);
    final badge = _BoundaryBadge(secret: step.secret);
    final connector = SizedBox(
      width: 28,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (!step.left)
            Icon(Icons.arrow_forward_rounded, size: 16, color: accent),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withAlpha(180),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
          if (step.left)
            Icon(Icons.arrow_back_rounded, size: 16, color: accent),
        ],
      ),
    );

    return SizedBox(
      height: step.detail == null ? 84 : 132,
      child: Row(
        children: step.left
            ? [
                Expanded(child: Row(children: [badge, card])),
                connector,
                const Expanded(child: SizedBox()),
              ]
            : [
                const Expanded(child: SizedBox()),
                connector,
                Expanded(child: Row(children: [card, badge])),
              ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.step, required this.accent});

  final _KeyStep step;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Expanded(
      child: Container(
        height: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF142036),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: const Color(0xFF2A466D)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(55),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent.withAlpha(12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: accent.withAlpha(130)),
                  ),
                  child: Icon(step.icon, color: accent, size: 18),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    step.title,
                    maxLines: 2,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              step.subtitle,
              maxLines: 2,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 10.5,
                height: 1.3,
              ),
            ),
            if (step.detail != null) ...[
              const SizedBox(height: 5),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.scaffoldBg.withAlpha(150),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  step.detail!,
                  style: const TextStyle(
                    color: AppTheme.primaryLight,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BoundaryBadge extends StatelessWidget {
  const _BoundaryBadge({required this.secret});

  final bool secret;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final color = secret ? AppTheme.gold : AppTheme.accent;
    return SizedBox(
      width: 38,
      child: Text(
        secret
            ? CitizenWalletApp.text("walletKeepSecret")
            : CitizenWalletApp.text("walletMayDisclose"),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          height: 1.45,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BackupNotice extends StatelessWidget {
  const _BackupNotice();

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF13243A),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: const Color(0xFF29486D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: AppTheme.accent, size: 26),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              CitizenWalletApp.text("walletBackupGuidance"),
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyStep {
  const _KeyStep({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.secret,
    required this.left,
    this.detail,
  });

  final String title;
  final String subtitle;
  final String? detail;
  final IconData icon;
  final bool secret;
  final bool left;
}
