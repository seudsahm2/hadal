import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';

BigInt previewNumber(String encoded) => BigInt.parse(
  base64Url
      .decode(base64Url.normalize(encoded))
      .map((v) => v.toRadixString(16).padLeft(2, '0'))
      .join(),
  radix: 16,
);

/// Keep the Supabase bearer private even at the test tunnel's TLS endpoint.
String sealSession(String token, String modulus) {
  final random = Random.secure();
  Uint8List bytes(int length) =>
      Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
  final key = bytes(32), iv = bytes(12);
  final rsa = OAEPEncoding.withSHA256(RSAEngine())
    ..init(
      true,
      ParametersWithRandom(
        PublicKeyParameter<RSAPublicKey>(
          RSAPublicKey(previewNumber(modulus), BigInt.from(65537)),
        ),
        FortunaRandom()..seed(KeyParameter(bytes(32))),
      ),
    );
  final cipher = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
  final data = utf8.encode(
    jsonEncode([DateTime.now().millisecondsSinceEpoch, token]),
  );
  return base64UrlEncode([...rsa.process(key), ...iv, ...cipher.process(data)]);
}
