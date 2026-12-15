import zlib from 'node:zlib';

// A QR code as a payment QR code is (EPC069-12): its text in bytes (UTF-8), error correction level
// M, version 13 at most. The algorithm is ISO/IEC 18004's.

const MAX_VERSION = 13;
// For level M, by version: the error correction codewords of each block, and the blocks.
const ECC_PER_BLOCK = [0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22];
const BLOCKS = [0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9];

// The field of the Reed-Solomon codes: GF(256), by x^8 + x^4 + x^3 + x^2 + 1.
const EXP = new Uint8Array(510);
const LOG = new Uint8Array(256);
for (let i = 0, x = 1; i < 255; i++) {
  EXP[i] = EXP[i + 255] = x;
  LOG[x] = i;
  x = (x << 1) ^ (x & 0x80 ? 0x11d : 0);
}
const multiply = (a, b) => (a && b ? EXP[LOG[a] + LOG[b]] : 0);

// The error correction codewords of [data]: the remainder of its division by the product of
// (x - 2^i) for the [length] first i.
function errorCorrection(data, length) {
  let divisor = [1];
  for (let i = 0; i < length; i++) {
    divisor = [...divisor, 0].map((c, j, all) => multiply(c, EXP[i]) ^ (j > 0 ? all[j - 1] : 0));
  }
  const remainder = new Array(length).fill(0);
  for (const byte of data) {
    const factor = byte ^ remainder.shift();
    remainder.push(0);
    divisor.slice(0, length).forEach((c, j) => (remainder[length - 1 - j] ^= multiply(c, factor)));
  }
  return remainder;
}

const sizeOf = (version) => version * 4 + 17;

// The centres of a version's alignment patterns, on both axes.
function alignments(version) {
  if (version === 1) return [];
  const count = Math.floor(version / 7) + 2;
  const step = Math.floor((version * 8 + count * 3 + 5) / (count * 4 - 4)) * 2;
  const positions = [6];
  for (let p = sizeOf(version) - 7; positions.length < count; p -= step) positions.splice(1, 0, p);
  return positions;
}

// The modules left to the codewords once the patterns and the format and version bits are placed.
function codewordsOf(version) {
  let modules = (16 * version + 128) * version + 64;
  if (version >= 2) {
    const count = Math.floor(version / 7) + 2;
    modules -= (25 * count - 10) * count - 55;
    if (version >= 7) modules -= 36;
  }
  return Math.floor(modules / 8);
}
const dataCodewordsOf = (version) => codewordsOf(version) - ECC_PER_BLOCK[version] * BLOCKS[version];
// A text of 256 bytes or more needs two bytes for its length, which versions 10 and up give it.
const lengthBitsOf = (version) => (version < 10 ? 8 : 16);

// The data codewords: the byte mode, the length, the bytes, then the padding the standard gives.
function dataCodewords(bytes, version) {
  const bits = [];
  const push = (value, length) => {
    for (let i = length - 1; i >= 0; i--) bits.push((value >>> i) & 1);
  };
  push(0b0100, 4);
  push(bytes.length, lengthBitsOf(version));
  for (const b of bytes) push(b, 8);
  const capacity = dataCodewordsOf(version) * 8;
  push(0, Math.min(4, capacity - bits.length));
  push(0, (8 - (bits.length % 8)) % 8);
  for (let pad = 0xec; bits.length < capacity; pad ^= 0xec ^ 0x11) push(pad, 8);
  const codewords = [];
  for (let i = 0; i < bits.length; i += 8) codewords.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  return codewords;
}

// Each block's data followed by its error correction, the blocks interleaved: the first codeword
// of each, then the second of each… The last blocks may hold one data codeword more than the first.
function interleaved(data, version) {
  const blocks = BLOCKS[version];
  const ecc = ECC_PER_BLOCK[version];
  const short = Math.floor(codewordsOf(version) / blocks) - ecc;
  const shortBlocks = blocks - (codewordsOf(version) % blocks);
  const parts = [];
  for (let i = 0, from = 0; i < blocks; i++) {
    const part = data.slice(from, from + short + (i < shortBlocks ? 0 : 1));
    from += part.length;
    parts.push({ data: part, ecc: errorCorrection(part, ecc) });
  }
  const out = [];
  for (let i = 0; i <= short; i++) for (const p of parts) if (i < p.data.length) out.push(p.data[i]);
  for (let i = 0; i < ecc; i++) for (const p of parts) out.push(p.ecc[i]);
  return out;
}

const MASKS = [
  (x, y) => (x + y) % 2 === 0,
  (x, y) => y % 2 === 0,
  (x) => x % 3 === 0,
  (x, y) => (x + y) % 3 === 0,
  (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0,
  (x, y) => ((x * y) % 2) + ((x * y) % 3) === 0,
  (x, y) => (((x * y) % 2) + ((x * y) % 3)) % 2 === 0,
  (x, y) => (((x + y) % 2) + ((x * y) % 3)) % 2 === 0,
];

// How hard a reader would find the matrix, by the standard's four rules: long runs of one colour,
// blocks of one colour, what looks like a finder pattern, and an uneven share of dark modules.
function penalty(modules) {
  const size = modules.length;
  const lines = [
    ...modules.map((row) => row.map(Number).join('')),
    ...modules.map((_, x) => modules.map((row) => Number(row[x])).join('')),
  ];
  let score = 0;
  for (const line of lines) {
    for (const run of line.match(/0{5,}|1{5,}/g) ?? []) score += run.length - 2;
    score += 40 * ((line.match(/(?=10111010000)/g) ?? []).length + (line.match(/(?=00001011101)/g) ?? []).length);
  }
  for (let y = 0; y < size - 1; y++) {
    for (let x = 0; x < size - 1; x++) {
      const colour = modules[y][x];
      if (colour === modules[y][x + 1] && colour === modules[y + 1][x] && colour === modules[y + 1][x + 1]) score += 3;
    }
  }
  const dark = modules.flat().filter(Boolean).length;
  return score + 10 * (Math.ceil(Math.abs(dark * 20 - size * size * 10) / (size * size)) - 1);
}

/** The modules of [text]'s QR code, row by row, true for a dark one. A text too long for one throws. */
export function qrModules(text) {
  const bytes = Buffer.from(text, 'utf8');
  let version = 1;
  while (4 + lengthBitsOf(version) + bytes.length * 8 > dataCodewordsOf(version) * 8) {
    if (++version > MAX_VERSION) throw new Error(`Too long for a payment QR code: ${bytes.length} bytes`);
  }
  const size = sizeOf(version);
  const modules = Array.from({ length: size }, () => new Array(size).fill(false));
  // What no codeword nor mask touches: the patterns, and the format and version bits.
  const reserved = Array.from({ length: size }, () => new Array(size).fill(false));
  const set = (x, y, dark) => {
    modules[y][x] = dark;
    reserved[y][x] = true;
  };

  for (let i = 0; i < size; i++) {
    set(6, i, i % 2 === 0);
    set(i, 6, i % 2 === 0);
  }
  for (const [cx, cy] of [[3, 3], [size - 4, 3], [3, size - 4]]) {
    for (let dy = -4; dy <= 4; dy++) {
      for (let dx = -4; dx <= 4; dx++) {
        const [x, y] = [cx + dx, cy + dy];
        const ring = Math.max(Math.abs(dx), Math.abs(dy));
        if (x >= 0 && x < size && y >= 0 && y < size) set(x, y, ring !== 2 && ring !== 4);
      }
    }
  }
  const centres = alignments(version);
  for (const cx of centres) {
    for (const cy of centres) {
      // Not where a finder pattern is.
      if ((cx === 6 && cy === 6) || (cx === 6 && cy === size - 7) || (cx === size - 7 && cy === 6)) continue;
      for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) set(cx + dx, cy + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
    }
  }
  // Level M and the mask, protected by a BCH code, twice.
  const formatBits = (mask) => {
    let remainder = mask;
    for (let i = 0; i < 10; i++) remainder = (remainder << 1) ^ ((remainder >>> 9) * 0x537);
    const bits = ((mask << 10) | remainder) ^ 0x5412;
    const bit = (i) => ((bits >>> i) & 1) === 1;
    for (let i = 0; i <= 5; i++) set(8, i, bit(i));
    set(8, 7, bit(6));
    set(8, 8, bit(7));
    set(7, 8, bit(8));
    for (let i = 9; i < 15; i++) set(14 - i, 8, bit(i));
    for (let i = 0; i < 8; i++) set(size - 1 - i, 8, bit(i));
    for (let i = 8; i < 15; i++) set(8, size - 15 + i, bit(i));
    set(8, size - 8, true);
  };
  formatBits(0);
  if (version >= 7) {
    let remainder = version;
    for (let i = 0; i < 12; i++) remainder = (remainder << 1) ^ ((remainder >>> 11) * 0x1f25);
    const bits = (version << 12) | remainder;
    for (let i = 0; i < 18; i++) {
      const [a, b] = [size - 11 + (i % 3), Math.floor(i / 3)];
      set(a, b, ((bits >>> i) & 1) === 1);
      set(b, a, ((bits >>> i) & 1) === 1);
    }
  }

  // The codewords, bit by bit, in columns of two modules from the right, up then down.
  const codewords = interleaved(dataCodewords(bytes, version), version);
  let placed = 0;
  for (let right = size - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let step = 0; step < size; step++) {
      for (const x of [right, right - 1]) {
        const y = ((right + 1) & 2) === 0 ? size - 1 - step : step;
        if (reserved[y][x] || placed >= codewords.length * 8) continue;
        modules[y][x] = ((codewords[placed >>> 3] >>> (7 - (placed & 7))) & 1) === 1;
        placed++;
      }
    }
  }

  // The mask that leaves the matrix the easiest to read.
  let best = null;
  for (const [mask, flips] of MASKS.entries()) {
    formatBits(mask);
    const masked = modules.map((row, y) => row.map((dark, x) => (!reserved[y][x] && flips(x, y) ? !dark : dark)));
    const score = penalty(masked);
    if (!best || score < best.score) best = { masked, score };
  }
  return best.masked;
}

const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type, 'latin1'), data]);
  const frame = Buffer.alloc(8);
  frame.writeUInt32BE(data.length, 0);
  frame.writeUInt32BE(zlib.crc32(body), 4);
  return Buffer.concat([frame.subarray(0, 4), body, frame.subarray(4)]);
};

/**
 * [text]'s QR code as a PNG image, dark on white: each module [scale] pixels wide, within the
 * margin of four modules a reader needs.
 */
export function qrPng(text, scale = 6) {
  const modules = qrModules(text);
  const margin = 4;
  const width = (modules.length + margin * 2) * scale;
  // One byte for a pixel, 0 for a dark one, and one before each row for its filter: none.
  const pixels = Buffer.alloc((width + 1) * width, 0xff);
  for (let y = 0; y < width; y++) {
    pixels[y * (width + 1)] = 0;
    for (let x = 0; x < width; x++) {
      if (modules[Math.floor(y / scale) - margin]?.[Math.floor(x / scale) - margin]) pixels[y * (width + 1) + 1 + x] = 0;
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(width, 4);
  header[8] = 8;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', zlib.deflateSync(pixels)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}
