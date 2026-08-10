// A minimal PNG reader — enough for what Chromium's screenshot API emits
// (8-bit, colour type 2 or 6, non-interlaced).
//
// This exists because the honest question in hero.mjs is "how much of the
// photograph reaches the screen", and every cheap proxy for that answers
// a different question. The first attempt compared PNG file sizes, which
// measures how well the crop compresses — a perfectly real number about
// the wrong thing, and exactly the trap README.md records under
// "Verifying the wrong proposition". Decoding costs about fifty lines and
// removes the doubt.
import zlib from 'node:zlib';

export function decode(buf) {
  if (buf.readUInt32BE(0) !== 0x89504e47) throw new Error('not a PNG');
  let off = 8, w = 0, h = 0, depth = 0, type = 0, interlace = 0;
  const idat = [];
  while (off < buf.length) {
    const len = buf.readUInt32BE(off);
    const tag = buf.toString('ascii', off + 4, off + 8);
    const data = buf.subarray(off + 8, off + 8 + len);
    if (tag === 'IHDR') {
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      depth = data[8]; type = data[9]; interlace = data[12];
    } else if (tag === 'IDAT') idat.push(data);
    else if (tag === 'IEND') break;
    off += 12 + len;
  }
  if (depth !== 8 || interlace !== 0 || (type !== 2 && type !== 6)) {
    throw new Error(`unsupported PNG: depth=${depth} type=${type} interlace=${interlace}`);
  }
  const ch = type === 6 ? 4 : 3;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = w * ch;
  const out = Buffer.alloc(h * stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, y * (stride + 1) + 1 + stride);
    const cur = out.subarray(y * stride, (y + 1) * stride);
    const prev = y === 0 ? null : out.subarray((y - 1) * stride, y * stride);
    for (let i = 0; i < stride; i++) {
      const a = i >= ch ? cur[i - ch] : 0;
      const b = prev ? prev[i] : 0;
      const c = prev && i >= ch ? prev[i - ch] : 0;
      let v = line[i];
      if (f === 1) v += a;
      else if (f === 2) v += b;
      else if (f === 3) v += (a + b) >> 1;
      else if (f === 4) {
        const pp = a + b - c;
        const pa = Math.abs(pp - a), pb = Math.abs(pp - b), pc = Math.abs(pp - c);
        v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
      cur[i] = v & 0xff;
    }
  }
  return { w, h, ch, data: out };
}

export const px = (img, x, y) => {
  const o = (y * img.w + x) * img.ch;
  return [img.data[o], img.data[o + 1], img.data[o + 2]];
};

const lin = (c) => ((c /= 255) <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
export const relLum = (r, g, b) => 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
export const contrast = (a, b) =>
  (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);

/// Mean absolute Laplacian over a box: "how much is going on here".
/// A flat fill scores near zero, a sharp photograph scores high, a
/// photograph buried under scrims scores somewhere in between.
export function detail(img, x0, y0, x1, y1) {
  const g = (x, y) => {
    const [r, gg, b] = px(img, x, y);
    return 0.2126 * r + 0.7152 * gg + 0.0722 * b;
  };
  let sum = 0, n = 0;
  for (let y = y0 + 1; y < y1 - 1; y++) {
    for (let x = x0 + 1; x < x1 - 1; x++) {
      sum += Math.abs(4 * g(x, y) - g(x - 1, y) - g(x + 1, y) - g(x, y - 1) - g(x, y + 1));
      n++;
    }
  }
  return n ? sum / n : 0;
}

/// The brightest GROUND pixel in a band — the one that leaves white text
/// the least to work with — and white's contrast against it.
///
/// Glyphs and their antialiased haloes are excluded by building a mask of
/// bright pixels and GROWING it by `pad`. Without the dilation the answer
/// is an antialiased letter edge every single time, and the number
/// measures font rendering rather than legibility: the first run of this
/// reported 2.32:1 and pointed at a pixel on the rim of a letter P.
export function worstWhiteOnGround(img, x0, y0, x1, y1, pad = 6) {
  const w = x1 - x0, h = y1 - y0;
  const bright = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const [r, g, b] = px(img, x0 + x, y0 + y);
      // Anything that might be type: near-white, or the ice-blue accent
      // the second headline line is set in.
      if ((r > 120 && g > 120 && b > 120) || (b > 120 && b - r > 40)) {
        bright[y * w + x] = 1;
      }
    }
  }
  const masked = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (!bright[y * w + x]) continue;
      for (let dy = -pad; dy <= pad; dy++) {
        for (let dx = -pad; dx <= pad; dx++) {
          const ny = y + dy, nx = x + dx;
          if (ny >= 0 && ny < h && nx >= 0 && nx < w) masked[ny * w + nx] = 1;
        }
      }
    }
  }
  const white = relLum(255, 255, 255);
  let worstL = -1, at = null, n = 0;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (masked[y * w + x]) continue;
      n++;
      const [r, g, b] = px(img, x0 + x, y0 + y);
      const l = relLum(r, g, b);
      if (l > worstL) { worstL = l; at = [x0 + x, y0 + y, r, g, b]; }
    }
  }
  return { ratio: n ? contrast(white, worstL) : NaN, at, sampled: n };
}
