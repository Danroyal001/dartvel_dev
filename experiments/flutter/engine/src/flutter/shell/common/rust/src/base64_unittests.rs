// Port of flutter/shell/common/base64_unittests.cc.

use super::base64::*;

#[test]
fn encode_strings() {
    let test = |input: &str, output: &str| {
        let mut buffer = [0u8; 256];
        let len = Base64::encode(input.as_bytes(), &mut buffer);
        assert!(len <= 256);
        assert_eq!(len, Base64::encoded_size(input.len()));
        let actual = std::str::from_utf8(&buffer[..len]).unwrap();
        assert_eq!(actual, output);
    };
    // Some arbitrary strings
    test("apple", "YXBwbGU=");
    test("BANANA", "QkFOQU5B");
    test("Cherry Pie", "Q2hlcnJ5IFBpZQ==");
    test("fLoCcInAuCiNiHiLiPiLiFiCaTiOn", "ZkxvQ2NJbkF1Q2lOaUhpTGlQaUxpRmlDYVRpT24=");
    test("", "");
}

#[test]
fn encode_bytes() {
    let test = |input: &[u8], output: &str| {
        let mut buffer = [0u8; 512];
        let len = Base64::encode(input, &mut buffer);
        assert!(len <= 512);
        assert_eq!(len, Base64::encoded_size(input.len()));
        let actual = std::str::from_utf8(&buffer[..len]).unwrap();
        assert_eq!(actual, output);
    };
    // Some arbitrary raw bytes
    let e: [u8; 7] = [0x02, 0x71, 0x82, 0x81, 0x82, 0x84, 0x59];
    test(&e, "AnGCgYKEWQ==");

    let pi: [u8; 6] = [0x03, 0x24, 0x3F, 0x6A, 0x88, 0x85];
    test(&pi, "AyQ/aoiF");

    let mut bytes = [0u8; 256];
    for (i, byte) in bytes.iter_mut().enumerate() {
        *byte = i as u8;
    }
    test(
        &bytes,
        concat!(
            "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gIS",
            "IjJCUmJygpKissLS4vMDEyMzQ1Njc4OTo7PD0+P0BBQkNERUZHSElKS0xNTk9QUVJTVFV",
            "WV1hZWltcXV5fYGFiY2RlZmdoaWprbG1ub3BxcnN0dXZ3eHl6e3x9fn+AgYKDhIWGh4iJ",
            "iouMjY6PkJGSk5SVlpeYmZqbnJ2en6ChoqOkpaanqKmqq6ytrq+wsbKztLW2t7i5uru8v",
            "b6/wMHCw8TFxsfIycrLzM3Oz9DR0tPU1dbX2Nna29zd3t/g4eLj5OXm5+jp6uvs7e7v8P",
            "Hy8/T19vf4+fr7/P3+/w=="
        ),
    );
}

#[test]
fn decode_strings_success() {
    let test = |input: &str, output: &str| {
        let mut buffer = [0u8; 256];
        let mut len = 0;
        let err = Base64::decode(input.as_bytes(), Some(&mut buffer), &mut len);
        assert_eq!(err, Error::kNone);
        assert!(len <= 256);
        let actual = std::str::from_utf8(&buffer[..len]).unwrap();
        assert_eq!(actual, output);
    };
    // Some arbitrary strings
    test("ZGF0ZQ==", "date");
    test("RWdncGxhbnQ=", "Eggplant");
    test("RmlzaCAmIENoaXBz", "Fish & Chips");
    test("U3VQZVJjQWxJZlJhR2lMaVN0SWNFeFBpQWxJZE9jSW9Vcw==", "SuPeRcAlIfRaGiLiStIcExPiAlIdOcIoUs");

    // Spaces are ignored
    test("Y X Bwb GU=", "apple");
}

#[test]
fn decode_strings_has_errors() {
    let test = |input: &str, expected_error: Error| {
        let mut buffer = [0u8; 256];
        let mut len = 0;
        let err = Base64::decode(input.as_bytes(), Some(&mut buffer), &mut len);
        assert_eq!(err, expected_error, "{input}");
    };

    test("Nuts&Bolts", Error::kBadChar);
    test("Error!", Error::kBadChar);
    test(":", Error::kBadChar);

    test("RmlzaCAmIENoaXBz=", Error::kBadPadding);
    // Some cases of bad padding may be ignored due to an internal optimization
    // test("ZGF0ZQ=", Error::kBadPadding);
    // test("RWdncGxhbnQ", Error::kBadPadding);
}

#[test]
fn decode_bytes() {
    let test = |input: &str, output: &[u8]| {
        let mut buffer = [0u8; 256];
        let mut len = 0;
        let err = Base64::decode(input.as_bytes(), Some(&mut buffer), &mut len);
        assert_eq!(err, Error::kNone);
        assert!(len <= 256);
        assert_eq!(output.len(), len, "{input}");
        for i in 0..len {
            assert_eq!(buffer[i], output[i], "{input}{i}");
        }
    };
    // Some arbitrary raw bytes, same as the byte output above
    let e: [u8; 7] = [0x02, 0x71, 0x82, 0x81, 0x82, 0x84, 0x59];
    test("AnGCgYKEWQ==", &e);

    let pi: [u8; 6] = [0x03, 0x24, 0x3F, 0x6A, 0x88, 0x85];
    test("AyQ/aoiF", &pi);
}
