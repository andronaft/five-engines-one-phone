export const N = 128;          // density points per axis, 1 m apart, index i = coordinate i - 64
export const HALF = 64;
export const CS = 16;          // chunk size in points
export const NC = N / CS;      // 8 chunks per axis
export const PAD = CS + 2;     // a mesh job gets points 16c-1 .. 16c+16 (18 per axis)

// sRGB hex -> linear floats (three.js renders in linear space and converts on output)
export function hexToLinear(hex: number): [number, number, number] {
  const f = (c: number) => {
    c /= 255;
    return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  };
  return [f((hex >> 16) & 255), f((hex >> 8) & 255), f(hex & 255)];
}
