// 选择助记词规格并创建钱包，在受保护页面完成助记词备份。 / Select the mnemonic phrase specification and create a wallet to complete the mnemonic phrase backup on the protected page.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/pages/mnemonic.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/wallet/password.dart';
import 'package:flutter/material.dart';

/// 创建新钱包页面。 / Create a new wallet page.
///
/// 选择助记词阶段保留正常返回；生成助记词进入备份展示后， / Select the mnemonic phrase stage to keep the normal return; after generating the mnemonic phrase into the backup display,
/// 禁止系统返回与边缘返回手势，仅允许“已备份，完成”退出。 / System return and edge return gestures are prohibited, and only "backed up, done" exit is allowed.
class CreateWalletPage extends StatefulWidget {
  const CreateWalletPage({super.key});

  @override
  State<CreateWalletPage> createState() => _CreateWalletPageState();
}

class _CreateWalletPageState extends State<CreateWalletPage>
    with SensitivePageMixin {
  final WalletManager _walletManager = WalletManager();
  bool _creating = false;
  int _wordCount = 12;
  WalletCreationResult? _result;
  final TextEditingController _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    late final WalletPassword password;
    try {
      password = WalletPassword.parse(_passwordController.text);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      return;
    }
    if (!await confirmWalletPasswordUse(context, password) || !mounted) return;
    if (!await ensureScreenshotProtection()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(CitizenWalletApp.text("walletCreateProtection"))));
      }
      return;
    }
    // password 只参与本次派生，确认后立即清空输入框且绝不持久化。 / Password only participates in this derivation. After confirmation, the input box will be emptied immediately and will never be permanent.
    _passwordController.clear();
    setState(() => _creating = true);
    try {
      final result = await _walletManager.createWallet(
        wordCount: _wordCount,
        password: password.value,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(CitizenWalletApp.text("walletCreateFailed", {'arg0': e}))));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _confirmBackup() {
    if (_result == null) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final page = _result != null && sensitiveContentHidden
        ? _buildProtectedPlaceholder()
        : Scaffold(
            appBar: AppBar(
              title: Text(CitizenWalletApp.text("uiCreateWallet")),
              centerTitle: true,
              automaticallyImplyLeading: _result == null,
            ),
            body: _result != null ? _buildMnemonicView() : _buildCreateView(),
          );
    // 生成前不注册返回拦截，保留原有按钮、系统返回和 iOS 左缘手势。 / Do not register for return blocking before generation, and keep the original button, system return and iOS left edge gestures.
    if (_result == null) return page;
    // 仅已生成助记词的备份展示阶段拦截所有用户返回。 / The backup display stage that has only generated mnemonic phrase intercepts all users' returns.
    return PopScope<bool>(canPop: false, child: page);
  }

  Widget _buildProtectedPlaceholder() {
    return Scaffold(
      appBar: AppBar(
        title: Text(CitizenWalletApp.text("uiCreateWallet")),
        centerTitle: true,
        automaticallyImplyLeading: _result == null,
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shield, size: 56),
            const SizedBox(height: 16),
            Text(
              sensitiveProtectionFailed
                  ? CitizenWalletApp.text("walletPhraseProtection")
                  : CitizenWalletApp.text("walletPhraseHidden"),
            ),
            if (sensitiveProtectionFailed) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: retryScreenshotProtection,
                child: Text(CitizenWalletApp.text("walletProtectionRetry")),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _confirmBackup,
                child: Text(CitizenWalletApp.text("walletBackupDone")),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCreateView() {
    // 从顶部开始排布，避免内容随可用高度垂直居中后落得过低；ListView 同时保证小屏不溢出。 / Start the layout from the top to avoid the content falling too low after being vertically centered at the available height; ListView also ensures that the small screen does not overflow.
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
      children: [
        Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withAlpha(50),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 36,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              CitizenWalletApp.text("walletChooseCount"),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 32),
            // 选中态仅用原有颜色区分，不显示勾号；词数选项与下方密码框同宽。 / The selected state is only distinguished by the original color and does not display a check mark; the word count option is the same width as the password box below.
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                      value: 12,
                      label: Text(CitizenWalletApp.text("walletWords12"))),
                  ButtonSegment(
                      value: 18,
                      label: Text(CitizenWalletApp.text("walletWords18"))),
                  ButtonSegment(
                      value: 24,
                      label: Text(CitizenWalletApp.text("walletWords24"))),
                ],
                selected: {_wordCount},
                onSelectionChanged: (v) => setState(() => _wordCount = v.first),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              // 18 词说明与实际 192 位熵一致；12/24 词说明保持原样。 / The 18-word description is consistent with the actual 192-bit entropy; the 12-24-word description remains the same.
              _wordCount == 24
                  ? CitizenWalletApp.text("walletEntropy256")
                  : _wordCount == 18
                      ? CitizenWalletApp.text("walletEntropy192")
                      : CitizenWalletApp.text("walletEntropy128"),
              style: const TextStyle(
                color: AppTheme.textTertiary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: WalletPasswordField(controller: _passwordController),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 260,
              child: FilledButton(
                onPressed: _creating ? null : _create,
                child: _creating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(CitizenWalletApp.text("uiCreateWallet")),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMnemonicView() {
    final result = _result!;
    final words = result.mnemonic.split(' ');
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // 警告横幅 / Warning banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: AppTheme.bannerDecoration(AppTheme.warning),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: AppTheme.warning,
                size: 20,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  CitizenWalletApp.text("walletPhrasePassword"),
                  style: TextStyle(
                    color: AppTheme.warning,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // 助记词卡片 / Mnemonic phrase card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: AppTheme.cardDecoration(radius: AppTheme.radiusLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.key_rounded,
                    color: AppTheme.primaryLight,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Text(
                    CitizenWalletApp.text("walletPhraseHandwrite"),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(words.length, (i) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${i + 1}. ',
                            style: const TextStyle(
                              color: AppTheme.textTertiary,
                              fontFamily: 'monospace',
                              fontSize: 13,
                            ),
                          ),
                          TextSpan(
                            text: words[i],
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // 钱包信息卡片 / Wallet information card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: AppTheme.primaryGradient,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    result.wallet.walletName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                result.primaryAccount.cc58Address,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontFamily: 'monospace',
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        FilledButton(
            onPressed: _confirmBackup,
            child: Text(CitizenWalletApp.text("walletBackupDone"))),
      ],
    );
  }
}

// 通过助记词和可选密码导入钱包，校验输入并提示导入结果。 / Import the wallet through mnemonic phrase and optional password, check the input and prompt the import result.

/// 导入钱包页面（通过助记词）。 / Import the wallet page (via mnemonic phrase).
class ImportWalletPage extends StatefulWidget {
  const ImportWalletPage({super.key});

  @override
  State<ImportWalletPage> createState() => _ImportWalletPageState();
}

class _ImportWalletPageState extends State<ImportWalletPage>
    with SensitivePageMixin {
  final WalletManager _walletManager = WalletManager();
  final TextEditingController _mnemonicController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _importing = false;

  @override
  void dispose() {
    _mnemonicController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final mnemonic = _mnemonicController.text.trim();
    if (mnemonic.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CitizenWalletApp.text("walletPhraseInput"))),
      );
      return;
    }

    // 在密码确认前提示词数错误；钱包导入入口仍会独立执行同一闭集校验。 / Prompt the wrong number of words before the password is confirmed; the wallet import entrance will still execute the same closed set check independently.
    final wordCount = mnemonic.split(RegExp(r'\s+')).length;
    if (wordCount != 12 && wordCount != 18 && wordCount != 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CitizenWalletApp.text("walletPhraseLength"))),
      );
      return;
    }

    setState(() => _importing = true);
    try {
      final password = WalletPassword.parse(_passwordController.text);
      if (!await confirmWalletPasswordUse(context, password) || !mounted) {
        return;
      }
      final result = await _walletManager.importWallet(
        mnemonic,
        password: password.value,
      );
      _mnemonicController.clear();
      _passwordController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(CitizenWalletApp.text(
                "walletImportedName", {'arg0': result.wallet.walletName}))),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(CitizenWalletApp.text("walletImportFailed", {'arg0': e}))),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    if (sensitiveContentHidden) {
      return buildHiddenPlaceholder(
          message: CitizenWalletApp.text("walletInputHidden"));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(CitizenWalletApp.text("walletEnterRecoveryPhrase")),
        centerTitle: true,
      ),
      // 候选词 Wrap 位于输入框**下方**，键盘升起时最容易被盖住。 / The Candidate Wrap Is Located Below The Input Box **, And The Keyboard Is Most Easily Covered When It Is Raised.
      // 顶部留白压到最小、标题与输入框间距收紧，把输入框和候选区整体上提， / The white space at the top is pressed to the minimum, the spacing between the title and the input box is tightened, and the input box and candidate area are raised as a whole.
      // 让候选词落在键盘上沿之上。 / Let the candidate words fall on the edge of the keyboard.
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: [
          Bip39InputField(controller: _mnemonicController, wordCount: 0),
          const SizedBox(height: 16),
          WalletPasswordField(controller: _passwordController),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _importing ? null : _import,
            child: _importing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(CitizenWalletApp.text("walletImportTitle")),
          ),
        ],
      ),
    );
  }
}
