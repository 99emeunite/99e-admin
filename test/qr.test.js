import { test, describe } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import zlib from 'node:zlib';
import { qrModules, qrPng } from '../server/qr.js';

const rows = (text) => qrModules(text).map((row) => row.map((dark) => (dark ? '#' : '.')).join(''));
const digest = (text) => crypto.createHash('sha256').update(rows(text).join('\n')).digest('hex');

// What a payment QR code of the meute says, as the Ventes and the reminders write it.
const EPC = ['BCD', '002', '1', 'SCT', '', 'Meute Fleur Rouge', 'BE68539007547034', 'EUR1235.00', '', '', 'Mowgli Jungle'].join('\n');

// The codes below were read back by a QR code reader (jsQR) when these tests were written: they
// say that the encoder still draws them.
describe('A QR code', () => {
  test('of a short text is the smallest one, of 21 modules', () => {
    assert.deepEqual(rows('99e Admin'), [
      '#######..#.##.#######',
      '#.....#...###.#.....#',
      '#.###.#.##....#.###.#',
      '#.###.#.#.....#.###.#',
      '#.###.#.#...#.#.###.#',
      '#.....#.#..#..#.....#',
      '#######.#.#.#.#######',
      '........#............',
      '#.#####..#.#..#####..',
      '###.#..#..###.###..##',
      '#..#..#.....##...##..',
      '#.#.##.#.#.###...###.',
      '.###..##..#.#.#.#...#',
      '........#...#########',
      '#######....#..#..##..',
      '#.....#.###....#..##.',
      '#.###.#.#..#........#',
      '#.###.#.##.######.#..',
      '#.###.#.#.#.#.#...#..',
      '#.....#..######..##..',
      '#######.#.#.#..#..##.',
    ]);
  });

  test('of a payment grows with its text, accents included, up to the largest a banking app must read', () => {
    assert.equal(rows(EPC).length, 37);
    assert.equal(digest(EPC), 'dbc31fc57ebd402173c0cd0c28c36b56050e34958cdee2d182d9c988a082b3c8');
    const long = 'Unité scoute — 99e '.repeat(15);
    assert.equal(rows(long).length, 69);
    assert.equal(digest(long), 'db850006d77108a0cbba5ee956aed51d9f453167dfd8d5b7f0498c2de0ef16f6');
  });

  test('holds 331 bytes at most: a longer text has none', () => {
    assert.equal(qrModules('x'.repeat(331)).length, 69);
    assert.throws(() => qrModules('x'.repeat(332)), /Too long/);
    assert.throws(() => qrModules('é'.repeat(166)), /Too long/);
  });

  test('is drawn as a PNG image, dark on white, within a margin of four modules', () => {
    const scale = 6;
    const png = qrPng(EPC, scale);
    assert.deepEqual([...png.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    const width = png.readUInt32BE(16);
    assert.deepEqual([width, png.readUInt32BE(20)], [(37 + 8) * scale, (37 + 8) * scale]);
    assert.deepEqual([...png.subarray(24, 29)], [8, 0, 0, 0, 0], '8 bits of grey, not interlaced');
    const length = png.readUInt32BE(33);
    assert.equal(png.subarray(37, 41).toString('latin1'), 'IDAT');
    const pixels = zlib.inflateSync(png.subarray(41, 41 + length));
    assert.equal(pixels.length, (width + 1) * width);
    // The pixel in the middle of a module, margin included.
    const dark = (x, y) => pixels[(y * scale + 3) * (width + 1) + 1 + x * scale + 3] === 0;
    const drawn = Array.from({ length: 45 }, (_, y) => Array.from({ length: 45 }, (_, x) => (dark(x, y) ? '#' : '.')).join(''));
    const margin = '.'.repeat(45);
    assert.deepEqual(drawn, [margin, margin, margin, margin, ...rows(EPC).map((row) => `....${row}....`), margin, margin, margin, margin]);
  });
});
