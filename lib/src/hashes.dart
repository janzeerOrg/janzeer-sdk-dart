/// Hash primitives exactly as the node uses them (`HashUtils`).
library;

import 'dart:typed_data';

import 'package:hashlib/hashlib.dart' as hl;

import 'bytes.dart';
import 'pbkdf2_sha256.dart';

/// SHA-256
Uint8List sha256(Uint8List data) => hl.sha256.convert(data).bytes;

/// `HashUtils.doubleSha256` — the transaction hash function.
Uint8List doubleSha256(Uint8List data) => sha256(sha256(data));

/// Double-SHA256 as lowercase hex — what the node calls the transaction `hash`.
String hashPreimage(Uint8List preimage) => bytesToHex(doubleSha256(preimage));

/// Keccak-256 (the Ethereum variant, NOT NIST SHA3-256) — addresses and the EIP-55 checksum.
Uint8List keccak256(Uint8List data) => hl.keccak256.convert(data).bytes;

/// HMAC-SHA512
Uint8List hmacSha512(Uint8List key, Uint8List msg) =>
    hl.HMAC(hl.sha512).by(key).convert(msg).bytes;

/// PBKDF2-HMAC-SHA512
Uint8List pbkdf2Sha512(
        Uint8List password, Uint8List salt, int iterations, int dkLen) =>
    hl.sha512
        .pbkdf2(salt, iterations: iterations, keyLength: dkLen)
        .convert(password)
        .bytes;

/// PBKDF2-HMAC-SHA256 (the vault's key derivation). Runs on the SDK's own two-compressions-per-round
/// implementation: same bytes as a generic derivator.
Uint8List pbkdf2Sha256(
        Uint8List password, Uint8List salt, int iterations, int dkLen) =>
    pbkdf2HmacSha256(password, salt, iterations, dkLen);
