import 'dart:typed_data';

import 'package:janzeer_sdk/src/bytes.dart';
import 'package:janzeer_sdk/src/secp256k1.dart';
import 'package:janzeer_sdk/src/signing.dart';
import 'package:test/test.dart';

/// (private key, digest, compressed public key, r, s) produced by an independent implementation (pointycastle 4.0.0,
/// RFC 6979 with HMAC-SHA256, s lowered), before the SDK moved to its own secp256k1. Edge scalars first.
const cases = <(String, String, String, String, String)>[
  (
    '0000000000000000000000000000000000000000000000000000000000000001',
    '0000000000000000000000000000000000000000000000000000000000000000',
    '0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798',
    'a0b37f8fba683cc68f6574cd43b39f0343a50008bf6ccea9d13231d9e7e2e1e4',
    '11edc8d307254296264aebfc3dc76cd8b668373a072fd64665b50000e9fcce52'
  ),
  (
    '0000000000000000000000000000000000000000000000000000000000000002',
    'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
    '02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5',
    'dd926427ae6b3df4a4e9242dc2261363b557b9af5e8c04a171f72bd8b295ebfa',
    '7e9ae9348c12debe52ee3df2557f5220c05df290aa8449025d5d29440411cf39'
  ),
  (
    'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140',
    'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140',
    '0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798',
    '775b77bfac3c9bb88544cf7ba7da61a4e6123c820a7af482b207e82214e5a4de',
    '57fcc4e78cba69e8728e72df755bb2d9b70c7546461d7fa17754a63a150d1245'
  ),
  (
    '7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0',
    'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364142',
    '0300000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c63',
    '4078beccc91a0d325d1e419f837f69c97131e179b2f055ca842fbab458fb4e59',
    '171ecae606d7031deff8260cc5e53ec235289f3932b59d9da110cfb4a93310ad'
  ),
  (
    '8000000000000000000000000000000000000000000000000000000000000000',
    '79be230116b161a1cd9d77c4a4a3637f0071e4e48fc333483269d76eb49d6d4a',
    '02b23790a42be63e1b251ad6c94fdef07271ec0aada31db6c3e8bd32043f8be384',
    '2722988168313312e1ebae8e6d8554c0be95e95d796b6bedac604739d83e01a1',
    '1f54fef858346cee6ffdf7c0b3be32a97056ceb81eb3183eb5acd7684fef3e1d'
  ),
  (
    'd426aa252668de7e3037625b903f3686b32ad64394a0df44a9bacca33ee7c218',
    '0c4345feaff8d24135bd56a567ff2c5ac54944d75897862cfdaad52632166963',
    '022052686b310a116063c1180257cb9fd6d0b454343d603df69acee39d86da6e9c',
    'be67773e2b960beada014ce78cd9cce7c936f9229e904a3cea18aaf78f2df59f',
    '1791e6c583089b5fac0d3afb5d89c75e139a0f1a29178ac649d24947c5fb4cc1'
  ),
  (
    '50258b54073c03ae7ad9d23d401367ef88d4b230719f7e53c4e61b861796c4f5',
    '309360f35a0162b64bc7387ff4817ef53de20797a7c3a0760596fe88cf1ee570',
    '03879c2224f47dbadc34b1e87051febd4aca2c50f9cfbd9dc472ee2cb938a35de9',
    'df715b1499bb1ebbb790788d85c510543415cd6b2b663f1730374ceef5529708',
    '456b69bb82e7a071ba5ae81adabc7465e8cc88a5eb058e3e6b8f47a83f2cf2c0'
  ),
  (
    '2a86e811c820de0454344b454c073e21bf80a2a7916f4c6d7d7277fef73e4a1f',
    'fa0a2ec0459311da80e0dddfa906a81a017c5ba0c949cd4e4a33d6ef4e799acf',
    '035e2cdb8bce4f81e93ca869dc9f79efdd8ae0811c31cd9196ddd9802e58b3a0df',
    'fa75508990dcb33dd3b7cc3f06888de55a4350e550d73efbd80bc56ab6ff6388',
    '6d7c396e58d0a16a0a9a478b17f57f254786f2b7344c5503a59a1c0efacf4eaf'
  ),
  (
    '9774c458dd21587168859ba3f40d52df37726cce94662d7bc0a0adb7c37b0ec5',
    '368c5dbb9816be1cd8e4410107ecc4a68819dd9ba6a2490b2881a803f703e1d8',
    '027f7dd9c2e4c0cfedb649841917d803a87e1f5e773b3dc6d7973af4a33d41bb57',
    'd7dd8adde06c45257bb377658aefb4689df681a4281f86ed83bc02318c1f2a17',
    '3df5dbfa976e45619869b424e3f2ce5fd57eea33de93484b7375f04b946832ee'
  ),
  (
    '874b6fb4b89d5520be5c7c0a20131aca262074f995573fe06ab09a9130712c16',
    'b1fc4527ec4afb83b1451665915bc934664179aebf071ac6e0043bc205687e7d',
    '02996ea7a41b4a1c25f7ea90b08193e7ea50b3a8e0279a1cc61b12d0d7da402d85',
    'c0b8153633e7ec2bd02b4b7ca8d7ad44eda9e1997ada4a4c526a76f356f509ad',
    '3fb26170352a911b6ba5e597e9a311fc7612558f394aa708867d1e9040b86a82'
  ),
  (
    'fbf5f1737611cad9addb56eff718d74d72a362f27c4a1c9a5d1348ddab9f2f8e',
    '81fc9343f2ff0d10f50b48415d863a7462813396d1b88fa47eaf6c34f638bd9d',
    '028fbda776c3f5baa10c4f9d013031e238717176c3ef44b2752193c1bca4ed3dd7',
    '02176e47e8c32bb239823ff892faf57c8a5e69cf480ab4085a6f5cd0420e92db',
    '1260fc318eac07865288ebe8f1e846b15bb3dd2dba6a85bb15a39e392f0385b0'
  ),
  (
    'facb080dd72309055d37220aa5820f1e3cd248c6a00c8d374b3f23776924f40d',
    '436ecc00d25f4b367c40d73a065809ce4786fa92f07d3b92bb8cb8dab89712ef',
    '03b27107c61f8d5f63168cdef728cec6bb8dbd5ee7eda3638cd7c0abc5e20b19c9',
    'c8a5a08d8a144802ef3478f76a671d878da300b27fbadf097e19091168d19757',
    '582a87f2ef4e1d0bb6d32387123517ce76988e14a51098a75d23bdb9b3ffbb99'
  ),
];

void main() {
  final n = secp256k1Order;

  test('public keys and signatures equal the independent implementation', () {
    for (final (d, h, pub, r, s) in cases) {
      final key = bytesToBigInt(hexToBytes(d));
      expect(bytesToHex(secp256k1PublicKey(key)), pub);
      final (gotR, gotS) = secp256k1Sign(key, hexToBytes(h));
      expect(bytesToHex(bigIntToBytes(gotR, 32)), r);
      expect(bytesToHex(bigIntToBytes(gotS, 32)), s);
      expect(gotS <= (n >> 1), isTrue, reason: 'low-S');
      expect(
          secp256k1Verify(hexToBytes(pub), hexToBytes(h), gotR, gotS), isTrue);
    }
  });

  test('RFC 6979 published secp256k1 vector', () {
    // key 1, SHA-256("Satoshi Nakamoto"): the widely published deterministic-signature vector
    final digest = hexToBytes(
        'a0dc65ffca799873cbea0ac274015b9526505daaaed385155425f7337704883e');
    final (r, s) = secp256k1Sign(BigInt.one, digest);
    expect(bytesToHex(bigIntToBytes(r, 32)),
        '934b1ea10a4b3c1757e2b0c017d0b6143ce3c9a7e6a4a49860d7a6ab210ee3d8');
    expect(bytesToHex(bigIntToBytes(s, 32)),
        '2442ce9d2b916064108014783e923ec36b49743e2ffa1c4496f01a512aafd9e5');
  });

  test('verify refuses a changed digest, value or key, and out-of-range values',
      () {
    final (d, h, pub, r, s) = cases.last;
    final key = hexToBytes(pub);
    final digest = hexToBytes(h);
    final rr = bytesToBigInt(hexToBytes(r));
    final ss = bytesToBigInt(hexToBytes(s));
    expect(secp256k1Verify(key, digest, rr, ss), isTrue);
    expect(secp256k1Verify(key, Uint8List.fromList(digest)..[0] ^= 1, rr, ss),
        isFalse);
    expect(secp256k1Verify(key, digest, rr + BigInt.one, ss), isFalse);
    expect(secp256k1Verify(key, digest, rr, ss + BigInt.one), isFalse);
    expect(secp256k1Verify(secp256k1PublicKey(BigInt.two), digest, rr, ss),
        isFalse);
    for (final bad in [BigInt.zero, n, n + BigInt.one, -BigInt.one]) {
      expect(secp256k1Verify(key, digest, bad, ss), isFalse);
      expect(secp256k1Verify(key, digest, rr, bad), isFalse);
    }
    // the high-S twin is a valid ECDSA signature; the node's rule (low-S only) is applied one level up
    expect(secp256k1Verify(key, digest, rr, n - ss), isTrue);
    expect(d.length, 64);
  });

  test('verifyHash applies the low-S rule and never throws', () {
    final (d, h, pub, _, _) = cases.last;
    final sig = signHash(h, d);
    expect(verifyHash(h, sig, pub), isTrue);
    final (r, s) = derDecode(base64ToBytes(sig));
    final high = bytesToBase64(derEncode(r, n - s));
    expect(verifyHash(h, high, pub), isFalse);
    expect(verifyHash(h, 'not base64 !!', pub), isFalse);
    expect(verifyHash(h, sig, 'zz'), isFalse);
    expect(verifyHash(h, sig, '04${pub.substring(2)}'), isFalse);
  });

  test('malformed public keys are not points', () {
    final good = hexToBytes(cases.first.$3);
    expect(secp256k1IsPublicKey(good), isTrue);
    expect(secp256k1IsPublicKey(Uint8List(0)), isFalse);
    expect(secp256k1IsPublicKey(Uint8List(33)), isFalse);
    expect(
        secp256k1IsPublicKey(Uint8List.fromList(good.sublist(0, 32))), isFalse);
    expect(secp256k1IsPublicKey(Uint8List.fromList([...good, 0])), isFalse);
    expect(secp256k1IsPublicKey(Uint8List.fromList([4, ...good.sublist(1)])),
        isFalse);
    // x = p - 1 … above the field prime is refused; x = 5 has no square root on this curve
    expect(
        secp256k1IsPublicKey(Uint8List.fromList([2, ...List.filled(32, 0xff)])),
        isFalse);
    expect(
        secp256k1IsPublicKey(Uint8List.fromList([2, ...List.filled(31, 0), 5])),
        isFalse);
  });

  test('a private key outside 0 < d < n is refused', () {
    for (final bad in [BigInt.zero, n, n + BigInt.one, -BigInt.one]) {
      expect(() => secp256k1PublicKey(bad), throwsArgumentError);
      expect(() => secp256k1Sign(bad, Uint8List(32)), throwsArgumentError);
    }
  });
}
