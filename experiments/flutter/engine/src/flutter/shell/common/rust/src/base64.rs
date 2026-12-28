// Port of flutter/shell/common/base64.h and base64.cc.
//
// Upstream's `Decode` reads its input as a C string: it stops at a NUL byte
// and, after the last byte, peeks one byte further (`if (*src)`), which its
// callers' NUL-terminated `std::string`s make a NUL. The port reads every
// position at or past the end of `src` as that NUL. `dst` may be absent
// (upstream's nullptr) to only measure, as upstream allows. `Encode`'s
// `FML_DCHECK(dstv)` has no counterpart: a slice is never null.

use fml::fml_dcheck_at;

const FILE: &str = "flutter/shell/common/base64.cc";

const DECODE_PAD: i8 = -2;
const ENCODE_PAD: usize = 64;

const K_DEFAULT_ENCODE: &[u8; 65] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=";

#[rustfmt::skip]
const K_DECODE_DATA: [i8; 80] = [
    62, -1, -1,         -1, 63, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, -1,
    -1, -1, DECODE_PAD, -1, -1, -1, 0,  1,  2,  3,  4,  5,  6,  7,  8,  9,
    10, 11, 12,         13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
    -1, -1, -1,         -1, -1, -1, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35,
    36, 37, 38,         39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51];

#[allow(non_camel_case_types)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    kNone,
    kBadPadding,
    kBadChar,
}

pub struct Base64;

impl Base64 {
    /// Base64 encodes src into dst, which must be large enough to receive
    /// the result. Returns the required length of dst for encoding.
    pub fn encode(src: &[u8], dst: &mut [u8]) -> usize {
        let length = src.len();
        let encode = K_DEFAULT_ENCODE;
        let remainder = length % 3;
        let end = length - remainder;
        let (mut s, mut d) = (0, 0);
        while s < end {
            let mut a = src[s] as u32;
            let mut b = src[s + 1] as u32;
            let mut c = src[s + 2] as u32;
            s += 3;
            let dd = c & 0x3F;
            c = (c >> 6 | b << 2) & 0x3F;
            b = (b >> 4 | a << 4) & 0x3F;
            a >>= 2;
            dst[d] = encode[a as usize];
            dst[d + 1] = encode[b as usize];
            dst[d + 2] = encode[c as usize];
            dst[d + 3] = encode[dd as usize];
            d += 4;
        }
        if remainder > 0 {
            let mut k1: i32 = 0;
            let mut k2: i32 = ENCODE_PAD as i32;
            let a = src[s] as i32;
            s += 1;
            if remainder == 2 {
                let b = src[s] as i32;
                k1 = b >> 4;
                k2 = (b << 2) & 0x3F;
            }
            dst[d] = encode[(a >> 2) as usize];
            dst[d + 1] = encode[((k1 | a << 4) & 0x3F) as usize];
            dst[d + 2] = encode[k2 as usize];
            dst[d + 3] = encode[ENCODE_PAD];
        }
        Base64::encoded_size(length)
    }

    /// Returns the length of the buffer that needs to be allocated to encode
    /// srcDataLength bytes.
    pub fn encoded_size(src_data_length: usize) -> usize {
        // Take the floor of division by 3 to find the number of groups that
        // need to be encoded. Each group takes 4 bytes to be represented in
        // base64.
        src_data_length.wrapping_add(2) / 3 * 4
    }

    /// Base64 decodes src into dst.
    ///
    /// This can be called once with `dst` absent to get the required size,
    /// then again with a buffer large enough to do the actual decoding.
    /// `dst_length` is assigned the length dst is required to be.
    pub fn decode(src: &[u8], mut dst: Option<&mut [u8]>, dst_length: &mut usize) -> Error {
        // The byte at `index`, as a C string reads it.
        let at = |index: usize| -> u8 { src.get(index).copied().unwrap_or(0) };

        let mut i: usize = 0;
        let mut pad_two = false;
        let mut pad_three = false;
        let end = src.len();
        let mut s = 0;
        while s < end {
            let mut bytes: [u8; 4] = [0, 0, 0, 0];
            let mut byte: usize = 0;
            loop {
                let src_byte = at(s);
                s += 1;
                if src_byte == 0 {
                    *dst_length = i;
                    return Error::kNone;
                }
                if src_byte <= b' ' {
                    // treat as white space
                    if byte < 4 {
                        continue;
                    }
                    break;
                }
                if !(b'+'..=b'z').contains(&src_byte) {
                    return Error::kBadChar;
                }
                let decoded = K_DECODE_DATA[(src_byte - b'+') as usize];
                bytes[byte] = decoded as u8;
                if decoded != DECODE_PAD {
                    if decoded < 0 {
                        return Error::kBadChar;
                    }
                    byte += 1;
                    if at(s) != 0 {
                        if byte < 4 {
                            continue;
                        }
                        break;
                    }
                    if byte == 0 {
                        *dst_length = i;
                        return Error::kNone;
                    }
                    if byte == 4 {
                        break;
                    }
                }
                // As an optimization, if we find an equals sign
                // we assume all future bytes to read are the
                // appropriate number of padding equals signs.
                if byte < 2 {
                    return Error::kBadPadding;
                }
                pad_three = true;
                if byte == 2 {
                    pad_two = true;
                }
                break;
            }
            let mut two: i32 = 0;
            let mut three: i32 = 0;
            if let Some(dst) = dst.as_deref_mut() {
                let mut one = ((bytes[0] as i32) << 2) as u8 as i32;
                two = bytes[1] as i32;
                one |= two >> 4;
                two = ((two << 4) & 0xFF) as u8 as i32;
                three = bytes[2] as i32;
                two |= three >> 2;
                three = ((three << 6) & 0xFF) as u8 as i32;
                three |= bytes[3] as i32;
                fml_dcheck_at!(FILE, 95, "one < 256 && two < 256 && three < 256", one < 256 && two < 256 && three < 256);
                dst[i] = one as u8;
            }
            i += 1;
            if pad_two {
                break;
            }
            if let Some(dst) = dst.as_deref_mut() {
                dst[i] = two as u8;
            }
            i += 1;
            if pad_three {
                break;
            }
            if let Some(dst) = dst.as_deref_mut() {
                dst[i] = three as u8;
            }
            i += 1;
        }
        *dst_length = i;
        Error::kNone
    }
}
