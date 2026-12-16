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

/// Tabelle di AES che uniscono SubBytes, ShiftRows e MixColumns: una lettura per byte e per giro.
final List<Uint32List> _te = () {
  final t = List.generate(4, (_) => Uint32List(256));
  for (var x = 0; x < 256; x++) {
    final s = _sbox[x], s2 = _xt(s), s3 = s2 ^ s;
    t[0][x] = (s2 << 24) | (s << 16) | (s << 8) | s3;
    t[1][x] = (s3 << 24) | (s2 << 16) | (s << 8) | s;
    t[2][x] = (s << 24) | (s3 << 16) | (s2 << 8) | s;
    t[3][x] = (s << 24) | (s << 16) | (s3 << 8) | s2;
  }
  return t;
}();

class Aes256 {
  /// Chiavi dei 15 giri come parole da 32 bit.
  final Uint32List _rk;
  Aes256(List<int> key) : _rk = _expand(Uint8List.fromList(key)) {
    if (key.length != 32) throw ArgumentError('chiave AES-256 di 32 byte');
  }

  static Uint32List _expand(Uint8List key) {
    if (key.length != 32) throw ArgumentError('chiave AES-256 di 32 byte');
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
    final rk = Uint32List(60);
    for (var i = 0; i < 60; i++) {
      rk[i] = (w[4 * i] << 24) | (w[4 * i + 1] << 16) | (w[4 * i + 2] << 8) | w[4 * i + 3];
    }
    return rk;
  }

  /// Cifra il blocco di 4 parole [inp] e scrive il risultato in [out] (anche lo stesso elenco).
  void encryptWords(Uint32List inp, Uint32List out) {
    final rk = _rk, t0 = _te[0], t1 = _te[1], t2 = _te[2], t3 = _te[3];
    var s0 = inp[0] ^ rk[0], s1 = inp[1] ^ rk[1], s2 = inp[2] ^ rk[2], s3 = inp[3] ^ rk[3];
    var k = 4;
    for (var r = 1; r < 14; r++, k += 4) {
      final a0 = t0[s0 >> 24] ^ t1[(s1 >> 16) & 255] ^ t2[(s2 >> 8) & 255] ^ t3[s3 & 255] ^ rk[k];
      final a1 = t0[s1 >> 24] ^ t1[(s2 >> 16) & 255] ^ t2[(s3 >> 8) & 255] ^ t3[s0 & 255] ^ rk[k + 1];
      final a2 = t0[s2 >> 24] ^ t1[(s3 >> 16) & 255] ^ t2[(s0 >> 8) & 255] ^ t3[s1 & 255] ^ rk[k + 2];
      final a3 = t0[s3 >> 24] ^ t1[(s0 >> 16) & 255] ^ t2[(s1 >> 8) & 255] ^ t3[s2 & 255] ^ rk[k + 3];
      s0 = a0;
      s1 = a1;
      s2 = a2;
      s3 = a3;
    }
    final s = _sbox;
    out[0] = ((s[s0 >> 24] << 24) | (s[(s1 >> 16) & 255] << 16) | (s[(s2 >> 8) & 255] << 8) | s[s3 & 255]) ^ rk[56];
    out[1] = ((s[s1 >> 24] << 24) | (s[(s2 >> 16) & 255] << 16) | (s[(s3 >> 8) & 255] << 8) | s[s0 & 255]) ^ rk[57];
    out[2] = ((s[s2 >> 24] << 24) | (s[(s3 >> 16) & 255] << 16) | (s[(s0 >> 8) & 255] << 8) | s[s1 & 255]) ^ rk[58];
    out[3] = ((s[s3 >> 24] << 24) | (s[(s0 >> 16) & 255] << 16) | (s[(s1 >> 8) & 255] << 8) | s[s2 & 255]) ^ rk[59];
  }

  /// Cifra un blocco di 16 byte.
  Uint8List encryptBlock(Uint8List input) {
    final w = _words(input, 0, 16);
    encryptWords(w, w);
    return _bytes(w);
  }
}

/// 16 byte (da [off], [n] validi, il resto a zero) come 4 parole da 32 bit.
Uint32List _words(Uint8List b, int off, int n) {
  final w = Uint32List(4);
  for (var i = 0; i < n; i++) {
    w[i >> 2] |= b[off + i] << (24 - 8 * (i & 3));
  }
  return w;
}

Uint8List _bytes(Uint32List w) {
  final o = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    o[i] = w[i >> 2] >> (24 - 8 * (i & 3));
  }
  return o;
}

// ---------------------------------------------------------------------------------------------
// GCM

/// Moltiplicazione in GF(2^128) secondo GCM (bit più significativo per primo). Lenta: serve solo a
/// preparare la tabella di [_Ghash].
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

/// GHASH con tabella precalcolata: per ognuno dei 32 mezzi byte e dei suoi 16 valori, il prodotto per H
/// già ridotto, come 4 parole da 32 bit. Moltiplicare è solo leggere e unire 32 voci.
class _Ghash {
  final Uint32List _m = Uint32List(32 * 16 * 4);
  _Ghash(Uint8List h) {
    for (var pos = 0; pos < 32; pos++) {
      for (var n = 1; n < 16; n++) {
        final x = Uint8List(16);
        x[pos >> 1] = (pos & 1) == 0 ? n << 4 : n;
        final w = _words(_gmul(x, h), 0, 16);
        _m.setRange((pos * 16 + n) * 4, (pos * 16 + n) * 4 + 4, w);
      }
    }
  }

  /// y ← y·H, sul posto.
  void mul(Uint32List y) {
    final m = _m;
    var z0 = 0, z1 = 0, z2 = 0, z3 = 0;
    for (var w = 0; w < 4; w++) {
      final v = y[w];
      for (var k = 0; k < 8; k++) {
        final n = (v >> (28 - 4 * k)) & 15;
        if (n == 0) continue;
        final i = ((w * 8 + k) * 16 + n) * 4;
        z0 ^= m[i];
        z1 ^= m[i + 1];
        z2 ^= m[i + 2];
        z3 ^= m[i + 3];
      }
    }
    y[0] = z0;
    y[1] = z1;
    y[2] = z2;
    y[3] = z3;
  }
}

Uint8List _gcm(List<int> key, List<int> iv, Uint8List data, bool encrypt, {Uint8List? tag}) {
  if (iv.length != 12) throw ArgumentError('iv GCM di 12 byte');
  final aes = Aes256(key);
  final h = Uint32List(4);
  aes.encryptWords(h, h);
  final gh = _Ghash(_bytes(h));
  final j0 = _words(Uint8List.fromList([...iv, 0, 0, 0, 1]), 0, 16);
  final ctr = Uint32List.fromList(j0), ks = Uint32List(4), y = Uint32List(4);
  final out = Uint8List(data.length);
  final len = data.length;
  for (var off = 0; off < len; off += 16) {
    ctr[3] = (ctr[3] + 1) & 0xffffffff; // contatore a 32 bit nell'ultima parola
    aes.encryptWords(ctr, ks);
    if (len - off >= 16) {
      for (var w = 0; w < 4; w++) {
        final i = off + 4 * w;
        final d = (data[i] << 24) | (data[i + 1] << 16) | (data[i + 2] << 8) | data[i + 3];
        final o = d ^ ks[w];
        out[i] = o >> 24;
        out[i + 1] = o >> 16;
        out[i + 2] = o >> 8;
        out[i + 3] = o;
        y[w] ^= encrypt ? o : d;
      }
    } else {
      final n = len - off;
      final c = Uint8List(16);
      for (var i = 0; i < n; i++) {
        out[off + i] = data[off + i] ^ (ks[i >> 2] >> (24 - 8 * (i & 3)));
        c[i] = encrypt ? out[off + i] : data[off + i];
      }
      final cw = _words(c, 0, 16);
      for (var w = 0; w < 4; w++) {
        y[w] ^= cw[w];
      }
    }
    gh.mul(y);
  }
  final bits = len * 8;
  y[2] ^= bits ~/ 0x100000000;
  y[3] ^= bits & 0xffffffff;
  gh.mul(y);
  aes.encryptWords(j0, ks);
  final t = Uint32List(4);
  for (var w = 0; w < 4; w++) {
    t[w] = ks[w] ^ y[w];
  }
  final tb = _bytes(t);
  if (encrypt) {
    return Uint8List(out.length + 16)
      ..setAll(0, out)
      ..setAll(out.length, tb);
  }
  var diff = 0;
  for (var i = 0; i < 16; i++) {
    diff |= tb[i] ^ tag![i];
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
