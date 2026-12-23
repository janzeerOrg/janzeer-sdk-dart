/// secp256k1 group arithmetic and ECDSA with the RFC 6979 nonce, on Dart's built-in [BigInt] (works on the VM, in
/// JavaScript and in WebAssembly). Only what the Janzeer scheme needs: a public key from a private scalar, signing
/// and verifying a digest. Proven against the node by the conformance vectors: signatures are deterministic, so they
/// must match bit for bit.
///
/// Like every [BigInt] implementation it does not run in constant time. Do not sign on a machine where an attacker
/// can time your process.
library;

import 'dart:typed_data';

import 'package:hashlib/hashlib.dart' as hl;

import 'bytes.dart';

/// Field prime `p = 2^256 - 2^32 - 977`.
final BigInt _p = BigInt.parse(
    'fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f',
    radix: 16);

/// Group order `n`.
final BigInt secp256k1Order = BigInt.parse(
    'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141',
    radix: 16);

final BigInt _gx = BigInt.parse(
    '79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798',
    radix: 16);
final BigInt _gy = BigInt.parse(
    '483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8',
    radix: 16);

final BigInt _zero = BigInt.zero;
final BigInt _one = BigInt.one;
final BigInt _two = BigInt.two;
final BigInt _three = BigInt.from(3);
final BigInt _seven = BigInt.from(7);
final BigInt _eight = BigInt.from(8);

/// A point in Jacobian coordinates `(X, Y, Z)` = affine `(X/Z^2, Y/Z^3)`; `Z = 0` is the point at infinity.
final class _Point {
  final BigInt x;
  final BigInt y;
  final BigInt z;
  const _Point(this.x, this.y, this.z);

  bool get isInfinity => z == _zero;
}

final _Point _infinity = _Point(_zero, _one, _zero);
final _Point _g = _Point(_gx, _gy, _one);

/// `2P` (curve coefficient a = 0).
_Point _double(_Point p) {
  if (p.isInfinity || p.y == _zero) return _infinity;
  final yy = (p.y * p.y) % _p;
  final s = (BigInt.from(4) * p.x * yy) % _p;
  final m = (_three * p.x * p.x) % _p;
  final x3 = (m * m - _two * s) % _p;
  final y3 = (m * (s - x3) - _eight * yy * yy) % _p;
  final z3 = (_two * p.y * p.z) % _p;
  return _Point(x3, y3, z3);
}

/// `P + Q`.
_Point _add(_Point p, _Point q) {
  if (p.isInfinity) return q;
  if (q.isInfinity) return p;
  final z1z1 = (p.z * p.z) % _p;
  final z2z2 = (q.z * q.z) % _p;
  final u1 = (p.x * z2z2) % _p;
  final u2 = (q.x * z1z1) % _p;
  final s1 = (p.y * q.z * z2z2) % _p;
  final s2 = (q.y * p.z * z1z1) % _p;
  if (u1 == u2) return s1 == s2 ? _double(p) : _infinity;
  final h = (u2 - u1) % _p;
  final r = (s2 - s1) % _p;
  final hh = (h * h) % _p;
  final hhh = (h * hh) % _p;
  final v = (u1 * hh) % _p;
  final x3 = (r * r - hhh - _two * v) % _p;
  final y3 = (r * (v - x3) - s1 * hhh) % _p;
  final z3 = (h * p.z * q.z) % _p;
  return _Point(x3, y3, z3);
}

/// `kP` for `0 <= k < n`, left-to-right over 4-bit windows.
_Point _multiply(_Point p, BigInt k) {
  final table = List<_Point>.filled(16, _infinity);
  table[1] = p;
  for (var i = 2; i < 16; i++) {
    table[i] = i.isEven ? _double(table[i >> 1]) : _add(table[i - 1], p);
  }
  var acc = _infinity;
  final nibbles = (k.bitLength + 3) ~/ 4;
  final mask = BigInt.from(15);
  for (var i = nibbles - 1; i >= 0; i--) {
    acc = _double(_double(_double(_double(acc))));
    final w = ((k >> (4 * i)) & mask).toInt();
    if (w != 0) acc = _add(acc, table[w]);
  }
  return acc;
}

/// Multiples `1G … 15G`, computed once: every signature and every key derivation multiplies G.
final List<_Point> _gTable = () {
  final t = List<_Point>.filled(16, _infinity);
  t[1] = _g;
  for (var i = 2; i < 16; i++) {
    t[i] = i.isEven ? _double(t[i >> 1]) : _add(t[i - 1], _g);
  }
  return t;
}();

_Point _multiplyG(BigInt k) {
  var acc = _infinity;
  final nibbles = (k.bitLength + 3) ~/ 4;
  final mask = BigInt.from(15);
  for (var i = nibbles - 1; i >= 0; i--) {
    acc = _double(_double(_double(_double(acc))));
    final w = ((k >> (4 * i)) & mask).toInt();
    if (w != 0) acc = _add(acc, _gTable[w]);
  }
  return acc;
}

/// Affine `(x, y)`, or null for the point at infinity.
(BigInt, BigInt)? _affine(_Point p) {
  if (p.isInfinity) return null;
  final zi = p.z.modInverse(_p);
  final zi2 = (zi * zi) % _p;
  return ((p.x * zi2) % _p, (p.y * zi2 * zi) % _p);
}

bool _validScalar(BigInt d) => d > _zero && d < secp256k1Order;

/// The 33-byte compressed public key `d·G` (`02`/`03` + X). Throws [ArgumentError] unless `0 < d < n`.
Uint8List secp256k1PublicKey(BigInt d) {
  if (!_validScalar(d)) {
    throw ArgumentError('private key out of range (0 < d < n)');
  }
  final (x, y) = _affine(_multiplyG(d))!;
  final out = Uint8List(33);
  out[0] = y.isEven ? 0x02 : 0x03;
  out.setRange(1, 33, bigIntToBytes(x, 32));
  return out;
}

/// Decodes a 33-byte compressed point, or returns null when it is not a point of the curve.
_Point? _decodeCompressed(Uint8List bytes) {
  if (bytes.length != 33 || (bytes[0] != 0x02 && bytes[0] != 0x03)) {
    return null;
  }
  final x = bytesToBigInt(Uint8List.sublistView(bytes, 1));
  if (x >= _p) return null;
  final rhs = (x * x * x + _seven) % _p;
  // p ≡ 3 (mod 4): a square root, when one exists, is rhs^((p+1)/4)
  var y = rhs.modPow((_p + _one) >> 2, _p);
  if ((y * y) % _p != rhs) return null;
  if (y.isOdd != (bytes[0] == 0x03)) y = _p - y;
  return _Point(x, y, _one);
}

/// The leftmost 256 bits of [digest] as an integer (FIPS 186, RFC 6979 `bits2int`).
BigInt _bitsToInt(Uint8List digest) {
  final v = bytesToBigInt(digest);
  final extra = digest.length * 8 - 256;
  return extra > 0 ? v >> extra : v;
}

Uint8List _hmac(Uint8List key, List<Uint8List> parts) {
  final sink = hl.HMAC(hl.sha256).by(key).createSink();
  for (final part in parts) {
    sink.add(part);
  }
  return sink.digest().bytes;
}

/// The RFC 6979 nonce generator (HMAC-SHA256, section 3.2): returns candidates for `k` until one is taken.
BigInt Function() _rfc6979(BigInt d, Uint8List digest) {
  final x = bigIntToBytes(d, 32);
  var m = _bitsToInt(digest);
  if (m >= secp256k1Order) m -= secp256k1Order;
  final h = bigIntToBytes(m, 32);
  var v = Uint8List(32)..fillRange(0, 32, 0x01);
  var k = Uint8List(32);
  final b0 = Uint8List.fromList([0x00]);
  final b1 = Uint8List.fromList([0x01]);
  k = _hmac(k, [v, b0, x, h]);
  v = _hmac(k, [v]);
  k = _hmac(k, [v, b1, x, h]);
  v = _hmac(k, [v]);
  return () {
    for (;;) {
      v = _hmac(k, [v]);
      final candidate = bytesToBigInt(v);
      if (_validScalar(candidate)) return candidate;
      k = _hmac(k, [v, b0]);
      v = _hmac(k, [v]);
    }
  };
}

/// ECDSA over [digest] with private scalar [d]: `(r, s)` with the RFC 6979 nonce and `s` in the lower half
/// (canonical low-S). Throws [ArgumentError] unless `0 < d < n`.
(BigInt, BigInt) secp256k1Sign(BigInt d, Uint8List digest) {
  if (!_validScalar(d)) {
    throw ArgumentError('private key out of range (0 < d < n)');
  }
  final n = secp256k1Order;
  final e = _bitsToInt(digest);
  final nextK = _rfc6979(d, digest);
  for (;;) {
    final k = nextK();
    final r = _affine(_multiplyG(k))!.$1 % n;
    if (r == _zero) continue;
    var s = (k.modInverse(n) * (e + d * r)) % n;
    if (s == _zero) continue;
    if (s > (n >> 1)) s = n - s;
    return (r, s);
  }
}

/// True when `(r, s)` is a valid signature of [digest] under the compressed public key [publicKey]. A malformed key
/// or an out-of-range value gives false. It does NOT check low-S: the caller decides that rule.
bool secp256k1Verify(
    Uint8List publicKey, Uint8List digest, BigInt r, BigInt s) {
  final n = secp256k1Order;
  if (!_validScalar(r) || !_validScalar(s)) return false;
  final q = _decodeCompressed(publicKey);
  if (q == null) return false;
  final e = _bitsToInt(digest);
  final w = s.modInverse(n);
  final u1 = (e * w) % n;
  final u2 = (r * w) % n;
  final point = _affine(_add(_multiplyG(u1), _multiply(q, u2)));
  if (point == null) return false;
  return point.$1 % n == r;
}

/// True when [publicKey] is a 33-byte compressed point of the curve.
bool secp256k1IsPublicKey(Uint8List publicKey) =>
    _decodeCompressed(publicKey) != null;
