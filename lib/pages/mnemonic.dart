// 提供带BIP39单词补全和候选选择的助记词输入组件。 / Provide mnemonic phrase input components with BIP39 word completion and candidate selection.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:bip39_mnemonic/bip39_mnemonic.dart' as bip39m;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:citizenwallet/pages/theme.dart';

/// BIP39 助记词输入组件，支持单词自动补全。 / BIP39 mnemonic phrase input component, which supports automatic word filling.
///
/// 用户输入字母时，自动展示匹配的 BIP39 单词供选择。 / When the user enters letters, the matching BIP39 words are automatically displayed for selection.
/// 选中后自动补全并跳到下一个单词。 / After selecting, it will automatically complete and jump to the next word.
class Bip39InputField extends StatefulWidget {
  const Bip39InputField({
    super.key,
    required this.controller,
    this.wordCount = 12,
  });

  final TextEditingController controller;

  /// 期望的助记词单词数量（12、18 或 24；0 表示导入时不预选数量）。 / The expected number of mnemonic phrase words (12, 18 or 24; 0 indicates that the number is not pre-selected when importing).
  final int wordCount;

  @override
  State<Bip39InputField> createState() => _Bip39InputFieldState();
}

class _Bip39InputFieldState extends State<Bip39InputField> {
  List<String> _suggestions = [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final text = widget.controller.text;
    if (_countWords(text) > 24) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }
    final currentWord = _currentWord(text);

    if (currentWord.isEmpty) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = []);
      return;
    }

    final prefix = currentWord.toLowerCase();
    final matches = bip39m.Language.english.list
        .where((w) => w.startsWith(prefix))
        .take(6)
        .toList(growable: false);
    setState(() => _suggestions = matches);
  }

  /// 提取光标处正在输入的（最后一个不完整的）单词。 / Extract the (last incomplete) word being entered at the cursor.
  String _currentWord(String text) {
    if (text.isEmpty) return '';
    // 如果末尾是空格，说明上一个单词已输完 / If there is a space at the end, it means that the previous word has been entered.
    if (text.endsWith(' ')) return '';
    final parts = text.split(RegExp(r'\s+'));
    return parts.isEmpty ? '' : parts.last;
  }

  void _selectWord(String word) {
    final text = widget.controller.text;
    final trimmed = text.trimRight();
    final parts = trimmed.split(RegExp(r'\s+'));

    // 替换最后一个不完整的单词 / Replace the last incomplete word
    if (parts.isNotEmpty) {
      parts[parts.length - 1] = word;
    } else {
      parts.add(word);
    }

    final newText = '${parts.join(' ')} ';
    // 候选词通过 controller 直接写入，也要遵守与键盘输入相同的 24 词上限。 / Candidate words are written directly through the controller, and the upper limit of 24 words is the same as the keyboard input.
    if (_countWords(newText) > 24) return;
    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
    setState(() => _suggestions = []);
  }

  int _countWords(String value) {
    final text = value.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  int get _enteredWordCount => _countWords(widget.controller.text);

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.controller,
          // 按单词而非字符截断，拒绝键入或粘贴产生的第 25 个词，同时允许修改前 24 词。 / Truncate by words instead of characters, refuse to type or paste the 25th word generated, and allow the first 24 words to be modified.
          inputFormatters: [
            TextInputFormatter.withFunction(
              (oldValue, newValue) =>
                  _countWords(newValue.text) <= 24 ? newValue : oldValue,
            ),
          ],
          maxLines: 4,
          style: const TextStyle(
            fontFamily: 'monospace',
            color: AppTheme.textPrimary,
            fontSize: 14,
            letterSpacing: 0.5,
          ),
          decoration: InputDecoration(
            hintText: CitizenWalletApp.text("walletEnterTheRecoveryPhrase"),
            counterText: CitizenWalletApp.text("ofWords", {
              'arg0': _enteredWordCount,
              'arg1': widget.wordCount > 0
                  ? widget.wordCount
                  : CitizenWalletApp.text("walletPhraseCounts")
            }),
          ),
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _suggestions.map((word) {
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  onTap: () => _selectWord(word),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withAlpha(20),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      border: Border.all(color: AppTheme.primary.withAlpha(40)),
                    ),
                    child: Text(
                      word,
                      style: const TextStyle(
                        color: AppTheme.primaryLight,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ],
      ],
    );
  }
}
