import 'dart:typed_data';
import 'package:pointycastle/digests/blake2b.dart';

String encodeCc58Address(List<int> account, int prefix) {
  if (account.length != 32 || account.any((b) => b < 0 || b > 255) || prefix < 1 || prefix > 2027) throw const FormatException('无效 CC58 账户或编号');
  final body = <int>[
    if (prefix < 64) prefix else ...[((prefix & 252) >> 2) | 64, (prefix >> 8) | ((prefix & 3) << 6)],
    ...account,
  ];
  final input = Uint8List.fromList([0x53, 0x53, 0x35, 0x38, 0x50, 0x52, 0x45, ...body]);
  final hash = Blake2bDigest(digestSize: 64).process(input);
  final bytes = [...body, ...hash.take(2)];
  var number = BigInt.zero;
  for (final byte in bytes) { number = (number << 8) | BigInt.from(byte); }
  const alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
  var result = '';
  while (number > BigInt.zero) { result = alphabet[(number % BigInt.from(58)).toInt()] + result; number ~/= BigInt.from(58); }
  return '1' * bytes.takeWhile((b) => b == 0).length + result;
}
