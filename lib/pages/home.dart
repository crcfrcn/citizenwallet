// 展示钱包列表并提供创建、导入及限定钱包范围的扫码入口。 / Display the list of wallets and provide a scanning entrance to create, import and limit the scope of the wallet.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/setup.dart';

import 'package:citizenwallet/pages/scan.dart';
import 'package:citizenwallet/pages/settings.dart';
import 'package:citizenwallet/pages/wallet.dart';

/// Lv1 钱包列表首页：只显示钱包名。点钱包进 Lv2 详情；扫码入口在每张钱包卡片(只扫本钱包)。 / Lv1 Wallet List Home Page: Only the wallet name is displayed. Click the wallet to enter Lv2 details; scan the code entrance on each wallet card (only scan this wallet).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final WalletManager _walletManager = WalletManager();
  List<Wallet> _wallets = [];
  bool _loading = true;
  bool _isRooted = false;

  @override
  void initState() {
    super.initState();
    _loadAll(showLoading: true);
    _checkRootStatus();
  }

  Future<void> _checkRootStatus() async {
    final rooted = await ScreenshotGuard.isDeviceRooted();
    if (!mounted) return;
    setState(() => _isRooted = rooted);
  }

  Future<void> _loadAll({bool showLoading = false}) async {
    if (showLoading) setState(() => _loading = true);
    try {
      final wallets = await _walletManager.getWallets();
      if (!mounted) return;
      setState(() {
        _wallets = wallets;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
          content:
              Text(CitizenWalletApp.text("walletLoadFailed", {'arg0': e}))));
    }
  }

  Future<void> _loadWallets() => _loadAll();

  Future<void> _openCreateWallet() async {
    final created = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const CreateWalletPage()));
    if (created == true) {
      await _loadWallets();
    }
  }

  Future<void> _openImportWallet() async {
    final imported = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ImportWalletPage()));
    if (imported == true) {
      await _loadWallets();
    }
  }

  /// 本钱包扫码签名：只匹配该钱包名下账户,跨钱包签名请求拒绝。 / Scan the code signature of this wallet: only matches the account under the wallet's name, and the cross-wallet signature request is rejected.
  Future<void> _openWalletScan(Wallet wallet) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ScanPage(wallet: wallet)));
    await _loadWallets();
  }

  void _showAddWalletMenu() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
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
              _buildBottomSheetItem(
                icon: Icons.add_circle_outline,
                label: CitizenWalletApp.text("uiCreateWallet"),
                subtitle: CitizenWalletApp.text("walletCreateDescription"),
                onTap: () {
                  Navigator.pop(context);
                  _openCreateWallet();
                },
              ),
              const SizedBox(height: 8),
              _buildBottomSheetItem(
                icon: Icons.download_rounded,
                label: CitizenWalletApp.text("walletImportTitle"),
                subtitle: CitizenWalletApp.text("walletImportDescription"),
                onTap: () {
                  Navigator.pop(context);
                  _openImportWallet();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomSheetItem({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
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

  Future<void> _openWalletDetail(Wallet wallet) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => WalletDetailPage(wallet: wallet)));
    await _loadWallets();
  }

  Future<void> _confirmDelete(Wallet wallet) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("uiDeleteWallet")),
        content: Text(
          CitizenWalletApp.text(
              "walletDeleteConfirm", {'arg0': wallet.walletName}),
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
      await _walletManager.deleteWallet(wallet.masterId);
      await _loadWallets();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
          content: Text(CitizenWalletApp.text("uiDeleteFailed", {'arg0': e}))));
    }
  }

  Future<void> _renameWallet(Wallet wallet) async {
    final controller = TextEditingController(text: wallet.walletName);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(CitizenWalletApp.text("uiRenameWallet")),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: WalletManager.maxWalletNameLength,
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
      await _walletManager.renameWallet(wallet.masterId, newName);
      await _loadWallets();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
          content: Text(CitizenWalletApp.text("uiRenameFailed", {'arg0': e}))));
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final hasWallets = _wallets.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.settings_outlined, size: 22),
          tooltip: CitizenWalletApp.text("settings"),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                'assets/icons/citizen-logo.png',
                key: const Key('citizenLogo'),
                width: 22,
                height: 22,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 8),
            Text(CitizenWalletApp.text("citizenWallet")),
          ],
        ),
        centerTitle: true,
        actions: [
          if (hasWallets)
            IconButton(
              icon: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(25),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.add,
                  size: 20,
                  color: AppTheme.primaryLight,
                ),
              ),
              tooltip: CitizenWalletApp.text("walletAddTitle"),
              onPressed: _showAddWalletMenu,
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: AppTheme.primary,
                strokeWidth: 2.5,
              ),
            )
          : Column(
              children: [
                if (_isRooted)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: AppTheme.bannerDecoration(AppTheme.danger),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_rounded,
                          color: AppTheme.danger,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            CitizenWalletApp.text("rootedDeviceWarning"),
                            style: TextStyle(
                              color: AppTheme.danger,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: hasWallets ? _buildWalletList() : _buildEmptyState(),
                ),
              ],
            ),
    );
  }

  Widget _buildEmptyState() {
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 用非对称上下留白整体上移内容；小屏时允许滚动，避免固定偏移造成溢出。 / Move the content up as a whole with asymmetrical up and down white white; scrolling is allowed when the screen is small to avoid overflow caused by fixed offset.
          const verticalPadding = 112.0;
          final minContentHeight = constraints.maxHeight > verticalPadding
              ? constraints.maxHeight - verticalPadding
              : 0.0;
          final minContentWidth =
              constraints.maxWidth > 64 ? constraints.maxWidth - 64 : 0.0;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 20, 32, 92),
            child: ConstrainedBox(
              // 强制内容占满扣除左右边距后的宽度，所有首屏元素严格水平居中。 / The mandatory content occupies the width after deducting the left and right margins, and all the elements of the first screen are strictly horizontally centered.
              constraints: BoxConstraints(
                minWidth: minContentWidth,
                minHeight: minContentHeight,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 40,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    CitizenWalletApp.text("walletEmptyTitle"),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    CitizenWalletApp.text("walletEmptyDescription"),
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 220,
                    child: FilledButton.icon(
                      onPressed: _openCreateWallet,
                      icon: const Icon(Icons.add, size: 20),
                      label: Text(CitizenWalletApp.text("uiCreateWallet")),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 220,
                    child: OutlinedButton.icon(
                      onPressed: _openImportWallet,
                      icon: const Icon(Icons.download_rounded, size: 20),
                      label: Text(CitizenWalletApp.text("walletImportTitle")),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWalletList() {
    final wallets = _wallets;
    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: wallets.length,
      // Flutter 3.44 的新回调已经把向下拖动目标按移除后的列表修正；两款 / The new callback of Flutter 3.44 has corrected the drag-down target to the removed list; two
      // 移动产品统一直接消费该索引，禁止再执行旧版 `newIndex -= 1`。 / Mobile products consume the index directly, and it is forbidden to execute the old version of `newIndex -= 1`.
      onReorderItem: (oldIndex, newIndex) =>
          _onReorderWallet(wallets, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Material(
          elevation: 0,
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          child: child,
        ),
        child: child,
      ),
      itemBuilder: (context, index) {
        final wallet = wallets[index];
        return _buildWalletCard(wallet, key: ValueKey(wallet.walletIndex));
      },
    );
  }

  Future<void> _onReorderWallet(
    List<Wallet> displayedWallets,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;
    if (oldIndex < 0 ||
        oldIndex >= displayedWallets.length ||
        newIndex < 0 ||
        newIndex >= displayedWallets.length) {
      return;
    }

    final reorderedDisplayed = List<Wallet>.of(displayedWallets);
    final moved = reorderedDisplayed.removeAt(oldIndex);
    reorderedDisplayed.insert(newIndex, moved);

    final displayedIndexes = displayedWallets.map((w) => w.walletIndex).toSet();
    final displayedSlotCount =
        _wallets.where((w) => displayedIndexes.contains(w.walletIndex)).length;
    if (displayedSlotCount != reorderedDisplayed.length) return;

    // 乐观更新前先快照,写库失败可回滚,避免"UI 已排好、库没保存、冷启动跳回"的静默失败。 / Take a snapshot before the optimistic update, and the failure of the write library can be rolled back to avoid the silent failure of "UI has been arranged, the library has not been saved, and the cold start jumps back".
    final previous = _wallets;
    var cursor = 0;
    final next = _wallets.map((w) {
      if (!displayedIndexes.contains(w.walletIndex)) return w;
      return reorderedDisplayed[cursor++];
    }).toList();
    setState(() => _wallets = next);

    try {
      await _walletManager.reorderWallets(next.map((w) => w.masterId).toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => _wallets = previous);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(
          content:
              Text(CitizenWalletApp.text("walletSortFailed", {'arg0': e}))));
    }
  }

  Widget _buildWalletCard(Wallet wallet, {Key? key}) {
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          onTap: () => _openWalletDetail(wallet),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.cardDecoration(),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: AppTheme.primaryLight,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    wallet.walletName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // 本钱包扫码签名(只扫本钱包账户)。 / Scan the code of this wallet to sign (only scan the account of this wallet).
                IconButton(
                  icon: SvgPicture.asset(
                    'assets/icons/scan-line.svg',
                    width: 20,
                    height: 20,
                    colorFilter: const ColorFilter.mode(
                      AppTheme.primaryLight,
                      BlendMode.srcIn,
                    ),
                  ),
                  tooltip: CitizenWalletApp.text("扫码签名"),
                  onPressed: () => _openWalletScan(wallet),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    color: AppTheme.textTertiary,
                    size: 20,
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'detail':
                        _openWalletDetail(wallet);
                      case 'rename':
                        _renameWallet(wallet);
                      case 'delete':
                        _confirmDelete(wallet);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                          SizedBox(width: 10),
                          Text(CitizenWalletApp.text("uiRename")),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'detail',
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                          SizedBox(width: 10),
                          Text(CitizenWalletApp.text("uiWalletDetails")),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppTheme.danger,
                          ),
                          SizedBox(width: 10),
                          Text(
                            CitizenWalletApp.text("uiDeleteWallet"),
                            style: TextStyle(color: AppTheme.danger),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
