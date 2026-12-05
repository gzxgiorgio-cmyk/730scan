// Cifratura dei backup, compatibile con la web app (Web Crypto):
// PBKDF2-HMAC-SHA256 per ricavare la chiave dalla password, AES-256-GCM per cifrare.
// Scritta in Dart puro per non dipendere da librerie esterne.
import 'dart:typed_data';

// ---------------------------------------------------------------------------------------------
// SHA-256

const _k = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, //
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
  0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa,
  0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb,
  0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624,
  0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb,
  0xbef9a3f7, 0xc67178f2,
];
const _h0 = <int>[0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];

int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

/// Elabora un blocco di 64 byte ([block] da [off]) aggiornando lo stato [h].
void _compress(Uint32List h, Uint8List block, int off, Uint32List w) {
  for (var i = 0; i < 16; i++) {
    final j = off + i * 4;
    w[i] = (block[j] << 24) | (block[j + 1] << 16) | (block[j + 2] << 8) | block[j + 3];
  }
  for (var i = 16; i < 64; i++) {
    final a = w[i - 15], b = w[i - 2];
    final s0 = _rotr(a, 7) ^ _rotr(a, 18) ^ (a >> 3);
    final s1 = _rotr(b, 17) ^ _rotr(b, 19) ^ (b >> 10);
    w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
  }
  var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
  for (var i = 0; i < 64; i++) {
    final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
    final ch = (e & f) ^ ((~e & 0xffffffff) & g);
    final t1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
    final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
    final maj = (a & b) ^ (a & c) ^ (b & c);
    final t2 = (s0 + maj) & 0xffffffff;
    hh = g;
    g = f;
    f = e;
    e = (d + t1) & 0xffffffff;
    d = c;
    c = b;
    b = a;
    a = (t1 + t2) & 0xffffffff;
  }
  h[0] = (h[0] + a) & 0xffffffff;
  h[1] = (h[1] + b) & 0xffffffff;
  h[2] = (h[2] + c) & 0xffffffff;
  h[3] = (h[3] + d) & 0xffffffff;
  h[4] = (h[4] + e) & 0xffffffff;
  h[5] = (h[5] + f) & 0xffffffff;
  h[6] = (h[6] + g) & 0xffffffff;
  h[7] = (h[7] + hh) & 0xffffffff;
}

Uint8List _out(Uint32List h) {
  final o = Uint8List(32);
  for (var i = 0; i < 8; i++) {
    o[i * 4] = h[i] >> 24;
    o[i * 4 + 1] = h[i] >> 16;
    o[i * 4 + 2] = h[i] >> 8;
    o[i * 4 + 3] = h[i];
  }
  return o;
}

/// SHA-256 di [data], partendo dallo stato [start] (già con [done] byte elaborati).
Uint8List _sha(Uint8List data, {Uint32List? start, int done = 0}) {
  final h = Uint32List.fromList(start ?? _h0);
  final w = Uint32List(64);
  final total = done + data.length;
  final padLen = ((data.length + 9 + 63) ~/ 64) * 64;
  final m = Uint8List(padLen)..setRange(0, data.length, data);
  m[data.length] = 0x80;
  final bits = total * 8;
  for (var i = 0; i < 8; i++) {
    m[padLen - 1 - i] = (bits >> (8 * i)) & 0xff;
  }
  for (var off = 0; off < padLen; off += 64) {
    _compress(h, m, off, w);
  }
  return _out(h);
}

Uint8List sha256(List<int> data) => _sha(Uint8List.fromList(data));

/// HMAC-SHA256 con stati interno ed esterno precalcolati (serve a PBKDF2, che lo ripete molte volte).
class _Hmac {
  final Uint32List inner = Uint32List.fromList(_h0), outer = Uint32List.fromList(_h0);
  _Hmac(List<int> key) {
    var k = Uint8List.fromList(key);
    if (k.length > 64) k = sha256(k);
    final ipad = Uint8List(64), opad = Uint8List(64);
    for (var i = 0; i < 64; i++) {
      final b = i < k.length ? k[i] : 0;
      ipad[i] = b ^ 0x36;
      opad[i] = b ^ 0x5c;
    }
    final w = Uint32List(64);
    _compress(inner, ipad, 0, w);
    _compress(outer, opad, 0, w);
  }
  Uint8List mac(Uint8List msg) => _sha(_sha(msg, start: inner, done: 64), start: outer, done: 64);
}

Uint8List hmacSha256(List<int> key, List<int> msg) => _Hmac(key).mac(Uint8List.fromList(msg));

/// PBKDF2-HMAC-SHA256: chiave di [len] byte da [password] e [salt].
Uint8List pbkdf2(List<int> password, List<int> salt, int iterations, int len) {
  final hm = _Hmac(password);
  final out = Uint8List(len);
  var pos = 0;
  for (var block = 1; pos < len; block++) {
    final s = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt)
      ..[salt.length] = block >> 24
      ..[salt.length + 1] = block >> 16
      ..[salt.length + 2] = block >> 8
      ..[salt.length + 3] = block;
    var u = hm.mac(s);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hm.mac(u);
      for (var j = 0; j < 32; j++) {
        t[j] ^= u[j];
      }
    }
    final n = (len - pos) < 32 ? len - pos : 32;
    out.setRange(pos, pos + n, t);
    pos += n;
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// AES-256 (solo cifratura del blocco: GCM usa il contatore anche per decifrare)

final Uint8List _sbox = () {
  final s = Uint8List(256);
  var p = 1, q = 1;
  int rotl8(int x, int n) => ((x << n) | (x >> (8 - n))) & 0xff;
  do {
    p = (p ^ ((p << 1) & 0xff) ^ ((p & 0x80) != 0 ? 0x1b : 0)) & 0xff;
    q ^= (q << 1) & 0xff;
    q ^= (q << 2) & 0xff;
    q ^= (q << 4) & 0xff;
    q &= 0xff;
    if ((q & 0x80) != 0) q ^= 0x09;
    s[p] = (q ^ rotl8(q, 1) ^ rotl8(q, 2) ^ rotl8(q, 3) ^ rotl8(q, 4) ^ 0x63) & 0xff;
  } while (p != 1);
  s[0] = 0x63;
  return s;
}();

int _xt(int b) => ((b << 1) ^ ((b & 0x80) != 0 ? 0x1b : 0)) & 0xff;

class Aes256 {
  final List<Uint8List> _rk;
  Aes256(List<int> key) : _rk = _expand(Uint8List.fromList(key)) {
    if (key.length != 32) throw ArgumentError('chiave AES-256 di 32 byte');
  }

  static List<Uint8List> _expand(Uint8List key) {
    final w = Uint8List(240)..setRange(0, 32, key);
    var rcon = 1;
    for (var i = 32; i < 240; i += 4) {
      var t0 = w[i - 4], t1 = w[i - 3], t2 = w[i - 2], t3 = w[i - 1];
      if (i % 32 == 0) {
        final x = t0;
        t0 = _sbox[t1] ^ rcon;
        t1 = _sbox[t2];
        t2 = _sbox[t3];
        t3 = _sbox[x];
        rcon = _xt(rcon);
      } else if (i % 32 == 16) {
        t0 = _sbox[t0];
        t1 = _sbox[t1];
        t2 = _sbox[t2];
        t3 = _sbox[t3];
      }
      w[i] = w[i - 32] ^ t0;
      w[i + 1] = w[i - 31] ^ t1;
      w[i + 2] = w[i - 30] ^ t2;
      w[i + 3] = w[i - 29] ^ t3;
    }
    return [for (var r = 0; r < 15; r++) Uint8List.sublistView(w, r * 16, r * 16 + 16)];
  }

  /// Cifra un blocco di 16 byte.
  Uint8List encryptBlock(Uint8List input) {
    final s = Uint8List.fromList(input);
    for (var i = 0; i < 16; i++) {
      s[i] ^= _rk[0][i];
    }
    final t = Uint8List(16);
    for (var r = 1; r <= 14; r++) {
      // SubBytes + ShiftRows
      for (var c = 0; c < 4; c++) {
        for (var row = 0; row < 4; row++) {
          t[c * 4 + row] = _sbox[s[((c + row) % 4) * 4 + row]];
        }
      }
      if (r < 14) {
        // MixColumns
        for (var c = 0; c < 4; c++) {
          final a0 = t[c * 4], a1 = t[c * 4 + 1], a2 = t[c * 4 + 2], a3 = t[c * 4 + 3];
          s[c * 4] = _xt(a0) ^ _xt(a1) ^ a1 ^ a2 ^ a3;
          s[c * 4 + 1] = a0 ^ _xt(a1) ^ _xt(a2) ^ a2 ^ a3;
          s[c * 4 + 2] = a0 ^ a1 ^ _xt(a2) ^ _xt(a3) ^ a3;
          s[c * 4 + 3] = _xt(a0) ^ a0 ^ a1 ^ a2 ^ _xt(a3);
        }
      } else {
        s.setAll(0, t);
      }
      for (var i = 0; i < 16; i++) {
        s[i] ^= _rk[r][i];
      }
    }
    return s;
  }
}

// ---------------------------------------------------------------------------------------------
// GCM

/// Moltiplicazione in GF(2^128) secondo GCM (bit più significativo per primo).
Uint8List _gmul(Uint8List x, Uint8List y) {
  final z = Uint8List(16);
  final v = Uint8List.fromList(y);
  for (var i = 0; i < 128; i++) {
    if ((x[i >> 3] >> (7 - (i & 7))) & 1 == 1) {
      for (var j = 0; j < 16; j++) {
        z[j] ^= v[j];
      }
    }
    final lsb = v[15] & 1;
    for (var j = 15; j > 0; j--) {
      v[j] = (v[j] >> 1) | ((v[j - 1] & 1) << 7);
    }
    v[0] >>= 1;
    if (lsb == 1) v[0] ^= 0xe1;
  }
  return z;
}

/// GHASH con tabella da 4 bit precalcolata (molto più veloce di [_gmul] su file grandi).
class _Ghash {
  final List<Uint8List> _m = List.filled(16 * 32, Uint8List(16));
  _Ghash(Uint8List h) {
    // tabella: per ogni posizione di nibble (32) e valore (16), il prodotto nibble·x^pos·H
    for (var pos = 0; pos < 32; pos++) {
      for (var n = 0; n < 16; n++) {
        final x = Uint8List(16);
        x[pos >> 1] = (pos & 1) == 0 ? n << 4 : n;
        _m[pos * 16 + n] = _gmul(x, h);
      }
    }
  }
  Uint8List mul(Uint8List x) {
    final z = Uint8List(16);
    for (var pos = 0; pos < 32; pos++) {
      final b = x[pos >> 1];
      final n = (pos & 1) == 0 ? b >> 4 : b & 15;
      if (n == 0) continue;
      final t = _m[pos * 16 + n];
      for (var j = 0; j < 16; j++) {
        z[j] ^= t[j];
      }
    }
    return z;
  }
}

Uint8List _gcm(List<int> key, List<int> iv, Uint8List data, bool encrypt, {Uint8List? tag}) {
  final aes = Aes256(key);
  final h = aes.encryptBlock(Uint8List(16));
  final gh = _Ghash(h);
  if (iv.length != 12) throw ArgumentError('iv GCM di 12 byte');
  final j0 = Uint8List(16)
    ..setRange(0, 12, iv)
    ..[15] = 1;
  final out = Uint8List(data.length);
  final ctr = Uint8List.fromList(j0);
  var y = Uint8List(16);
  void absorb(Uint8List block, int len) {
    for (var i = 0; i < len; i++) {
      y[i] ^= block[i];
    }
    y = gh.mul(y);
  }

  for (var off = 0; off < data.length; off += 16) {
    // contatore a 32 bit nelle ultime 4 posizioni
    for (var i = 15; i >= 12; i--) {
      ctr[i] = (ctr[i] + 1) & 0xff;
      if (ctr[i] != 0) break;
    }
    final ks = aes.encryptBlock(ctr);
    final n = data.length - off < 16 ? data.length - off : 16;
    final cblock = Uint8List(16);
    for (var i = 0; i < n; i++) {
      out[off + i] = data[off + i] ^ ks[i];
      cblock[i] = encrypt ? out[off + i] : data[off + i];
    }
    absorb(cblock, 16);
  }
  final lens = Uint8List(16);
  final bits = data.length * 8;
  for (var i = 0; i < 8; i++) {
    lens[15 - i] = (bits >> (8 * i)) & 0xff;
  }
  absorb(lens, 16);
  final s = aes.encryptBlock(j0);
  final t = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    t[i] = s[i] ^ y[i];
  }
  if (encrypt) {
    return Uint8List(out.length + 16)
      ..setAll(0, out)
      ..setAll(out.length, t);
  }
  var diff = 0;
  for (var i = 0; i < 16; i++) {
    diff |= t[i] ^ tag![i];
  }
  if (diff != 0) {
    throw const FormatException('password errata o file danneggiato');
  }
  return out;
}

/// Cifra con AES-256-GCM: restituisce testo cifrato seguito dall'etichetta di 16 byte (come Web Crypto).
Uint8List aesGcmEncrypt(List<int> key, List<int> iv, List<int> plain) => _gcm(key, iv, Uint8List.fromList(plain), true);

/// Decifra il formato di [aesGcmEncrypt]; lancia FormatException se la password è sbagliata.
Uint8List aesGcmDecrypt(List<int> key, List<int> iv, List<int> sealed) {
  if (sealed.length < 16) throw const FormatException('file danneggiato');
  final s = Uint8List.fromList(sealed);
  return _gcm(key, iv, Uint8List.sublistView(s, 0, s.length - 16), false, tag: Uint8List.sublistView(s, s.length - 16));
}
