// Port of flutter/display_list/dl_color_unittests.cc; every TEST, in order.
// Upstream passes double literals to float parameters; the f32 literals here
// are the same values after that conversion.
#![forbid(unsafe_code)]
use display_list::dl_color::{DlColor, DlColorSpace};

fn arrays_equal(ints: &[u32], colors: &[DlColor]) {
    for (i, (int, color)) in ints.iter().zip(colors).enumerate() {
        assert_eq!(*int, color.argb(), " index:{i}");
    }
}

fn near(a: f32, b: f32, tolerance: f64) {
    assert!(((a as f64) - (b as f64)).abs() <= tolerance, "{a} vs {b}");
}

#[test]
fn default_value() {
    let color = DlColor::new();
    assert_eq!(color.get_alpha_f(), 1.0);
    assert_eq!(color.get_red_f(), 0.0);
    assert_eq!(color.get_green_f(), 0.0);
    assert_eq!(color.get_blue_f(), 0.0);
    assert_eq!(color.get_color_space(), DlColorSpace::SRGB);
    assert_eq!(DlColor::default(), color);
}

#[test]
fn array_interchangeable_with_uint32() {
    let ints = [0xFF000000, 0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0xF1F2F3F4];
    let colors = [
        DlColor::kBlack(),
        DlColor::kRed(),
        DlColor::kGreen(),
        DlColor::kBlue(),
        DlColor::from_argb(0xF1F2F3F4),
    ];
    arrays_equal(&ints, &colors);
}

#[test]
fn dl_color_float_constructor() {
    assert_eq!(DlColor::ARGB(1.0, 1.0, 1.0, 1.0), DlColor::from_argb(0xFFFFFFFF));
    assert_eq!(DlColor::ARGB(0.0, 0.0, 0.0, 0.0), DlColor::from_argb(0x00000000));
    assert!(DlColor::ARGB(0.5, 0.5, 0.5, 0.5).is_close(&DlColor::from_argb(0x80808080)));
    assert!(DlColor::ARGB(1.0, 0.0, 0.5, 1.0).is_close(&DlColor::from_argb(0xFF0080FF)));

    assert_eq!(DlColor::RGBA(1.0, 1.0, 1.0, 1.0), DlColor::from_argb(0xFFFFFFFF));
    assert_eq!(DlColor::RGBA(0.0, 0.0, 0.0, 0.0), DlColor::from_argb(0x00000000));
    assert!(DlColor::RGBA(0.5, 0.5, 0.5, 0.5).is_close(&DlColor::from_argb(0x80808080)));
    assert!(DlColor::RGBA(1.0, 0.0, 0.5, 1.0).is_close(&DlColor::from_argb(0xFFFF0080)));
}

fn check_components(test: DlColor, ints: [i32; 4], floats: [f32; 4]) {
    assert_eq!(test.get_alpha(), ints[0]);
    assert_eq!(test.get_red(), ints[1]);
    assert_eq!(test.get_green(), ints[2]);
    assert_eq!(test.get_blue(), ints[3]);
    assert_eq!(test.get_alpha_f(), floats[0]);
    assert_eq!(test.get_red_f(), floats[1]);
    assert_eq!(test.get_green_f(), floats[2]);
    assert_eq!(test.get_blue_f(), floats[3]);
}

#[test]
fn dl_color_component_getters() {
    check_components(DlColor::from_argb(0xFFFFFFFF), [0xFF; 4], [1.0; 4]);
    check_components(DlColor::ARGB(1.0, 1.0, 1.0, 1.0), [0xFF; 4], [1.0; 4]);
    check_components(DlColor::from_argb(0x00000000), [0; 4], [0.0; 4]);
    check_components(DlColor::ARGB(0.0, 0.0, 0.0, 0.0), [0; 4], [0.0; 4]);

    {
        let test = DlColor::from_argb(0x7F7F7F7F);
        assert_eq!(test.get_alpha(), 0x7F);
        assert_eq!(test.get_red(), 0x7F);
        assert_eq!(test.get_green(), 0x7F);
        assert_eq!(test.get_blue(), 0x7F);
        let half = 127.0f32 * (1.0f32 / 255.0);
        near(test.get_alpha_f(), half, 0.00001);
        near(test.get_red_f(), half, 0.00001);
        near(test.get_green_f(), half, 0.00001);
        near(test.get_blue_f(), half, 0.00001);
    }

    check_components(DlColor::ARGB(0.5, 0.5, 0.5, 0.5), [0x80; 4], [0.5; 4]);

    {
        let test = DlColor::from_argb(0x1F2F3F4F);
        assert_eq!(test.get_alpha(), 0x1F);
        assert_eq!(test.get_red(), 0x2F);
        assert_eq!(test.get_green(), 0x3F);
        assert_eq!(test.get_blue(), 0x4F);
        near(test.get_alpha_f(), 0x1f as f32 * (1.0 / 255.0), 0.00001);
        near(test.get_red_f(), 0x2f as f32 * (1.0 / 255.0), 0.00001);
        near(test.get_green_f(), 0x3f as f32 * (1.0 / 255.0), 0.00001);
        near(test.get_blue_f(), 0x4f as f32 * (1.0 / 255.0), 0.00001);
    }

    let rounded = |v: f32| (v * 255.0).round() as i32;
    check_components(
        DlColor::ARGB(0.1, 0.2, 0.3, 0.4),
        [rounded(0.1), rounded(0.2), rounded(0.3), rounded(0.4)],
        [0.1, 0.2, 0.3, 0.4],
    );
    check_components(
        DlColor::RGBA(0.2, 0.3, 0.4, 0.1),
        [rounded(0.1), rounded(0.2), rounded(0.3), rounded(0.4)],
        [0.1, 0.2, 0.3, 0.4],
    );
}

#[test]
fn dl_color_opaque_transparent() {
    let test_argb = |a: i32, r: i32, g: i32, b: i32| {
        assert!((0..=255).contains(&a));
        assert!((0..=255).contains(&r));
        assert!((0..=255).contains(&g));
        assert!((0..=255).contains(&b));

        let argb = ((a << 24) | (r << 16) | (g << 8) | b) as u32;
        let is_opaque = a == 255;
        let is_transparent = a == 0;

        assert_eq!(DlColor::from_argb(argb).is_opaque(), is_opaque);
        assert_eq!(DlColor::from_argb(argb).is_transparent(), is_transparent);

        let a_f = a as f32 * (1.0f32 / 255.0);
        let r_f = r as f32 * (1.0f32 / 255.0);
        let g_f = g as f32 * (1.0f32 / 255.0);
        let b_f = b as f32 * (1.0f32 / 255.0);

        assert_eq!(DlColor::ARGB(a_f, r_f, g_f, b_f).is_opaque(), is_opaque);
        assert_eq!(DlColor::ARGB(a_f, r_f, g_f, b_f).is_transparent(), is_transparent);

        assert_eq!(DlColor::RGBA(r_f, g_f, b_f, a_f).is_opaque(), is_opaque);
        assert_eq!(DlColor::RGBA(r_f, g_f, b_f, a_f).is_transparent(), is_transparent);
    };

    for r in (0..=255).step_by(15) {
        for g in (0..=255).step_by(15) {
            for b in (0..=255).step_by(15) {
                test_argb(0, r, g, b);
                for a in (15..255).step_by(15) {
                    test_argb(a, r, g, b);
                }
                test_argb(255, r, g, b);
            }
        }
    }
}

fn c(a: f32, r: f32, g: f32, b: f32, space: DlColorSpace) -> DlColor {
    DlColor::with_space(a, r, g, b, space)
}
use DlColorSpace::{DisplayP3 as P3, ExtendedSRGB as XSRGB, SRGB};

#[test]
fn equality_with_colorspace() {
    assert!(c(0.9, 0.8, 0.7, 0.6, SRGB) == c(0.9, 0.8, 0.7, 0.6, SRGB));
    assert!(!(c(0.9, 0.8, 0.7, 0.6, SRGB) == c(0.9, 0.8, 0.7, 0.6, XSRGB)));
    assert!(!(c(0.9, 0.8, 0.7, 0.6, SRGB) != c(0.9, 0.8, 0.7, 0.6, SRGB)));
    assert!(c(0.9, 0.8, 0.7, 0.6, SRGB) != c(0.9, 0.8, 0.7, 0.6, XSRGB));
}

#[test]
fn equality_with_extended_srgb() {
    assert!(c(1.0, 1.1, -0.2, 0.1, XSRGB) == c(1.0, 1.1, -0.2, 0.1, XSRGB));
    assert!(!(c(1.0, 1.1, -0.2, 0.1, XSRGB) == c(1.0, 1.0, 0.0, 0.0, XSRGB)));
}

#[test]
fn color_space_srgb_to_srgb() {
    let srgb = c(0.9, 0.8, 0.7, 0.6, SRGB);
    assert_eq!(srgb, srgb.with_color_space(SRGB));
}

#[test]
fn color_space_srgb_to_extended_srgb() {
    let srgb = c(0.9, 0.8, 0.7, 0.6, SRGB);
    assert_eq!(c(0.9, 0.8, 0.7, 0.6, XSRGB), srgb.with_color_space(XSRGB));
}

#[test]
fn color_space_extended_srgb_to_extended_srgb() {
    let xsrgb = c(0.9, 0.8, 0.7, 0.6, XSRGB);
    assert_eq!(c(0.9, 0.8, 0.7, 0.6, XSRGB), xsrgb.with_color_space(XSRGB));
}

#[test]
fn color_space_extended_srgb_to_srgb() {
    let xsrgb1 = c(0.9, 0.8, 0.7, 0.6, XSRGB);
    assert_eq!(c(0.9, 0.8, 0.7, 0.6, SRGB), xsrgb1.with_color_space(SRGB));

    let xsrgb2 = c(0.9, 1.1, -0.1, 0.6, XSRGB);
    assert_eq!(c(0.9, 1.0, 0.0, 0.6, SRGB), xsrgb2.with_color_space(SRGB));
}

#[test]
fn color_space_p3_to_p3() {
    let p3 = c(0.9, 0.8, 0.7, 0.6, P3);
    assert_eq!(c(0.9, 0.8, 0.7, 0.6, P3), p3.with_color_space(P3));
}

#[test]
fn color_space_p3_to_extended_srgb() {
    let red = c(0.9, 1.0, 0.0, 0.0, P3);
    assert!(c(0.9, 1.0931, -0.2268, -0.1501, XSRGB).is_close(&red.with_color_space(XSRGB)), "{:?}", red.with_color_space(XSRGB));

    let green = c(0.9, 0.0, 1.0, 0.0, P3);
    assert!(c(0.9, -0.5116, 1.0183, -0.3106, XSRGB).is_close(&green.with_color_space(XSRGB)), "{:?}", green.with_color_space(XSRGB));

    let blue = c(0.9, 0.0, 0.0, 1.0, P3);
    assert!(c(0.9, -0.0004, 0.0003, 1.0420, XSRGB).is_close(&blue.with_color_space(XSRGB)), "{:?}", blue.with_color_space(XSRGB));
}

// Verifies that P3-to-sRGB conversion operates in linear light.
#[test]
fn color_space_p3_to_extended_srgb_linear_light() {
    let p3_teal = c(1.0, 30.0 / 255.0, 202.0 / 255.0, 211.0 / 255.0, P3);
    let expected_teal = c(1.0, -0.3764, 0.8065, 0.8372, XSRGB);
    assert!(expected_teal.is_close(&p3_teal.with_color_space(XSRGB)), "{:?}", p3_teal.with_color_space(XSRGB));

    let p3_max_teal = c(1.0, 0.0, 1.0, 1.0, P3);
    let expected_max_teal = c(1.0, -0.5116, 1.0183, 1.0086, XSRGB);
    assert!(expected_max_teal.is_close(&p3_max_teal.with_color_space(XSRGB)), "{:?}", p3_max_teal.with_color_space(XSRGB));
}

#[test]
fn color_space_p3_to_srgb() {
    let red = c(0.9, 1.0, 0.0, 0.0, P3);
    assert!(c(0.9, 1.0, 0.0, 0.0, SRGB).is_close(&red.with_color_space(SRGB)));

    let green = c(0.9, 0.0, 1.0, 0.0, P3);
    assert!(c(0.9, 0.0, 1.0, 0.0, SRGB).is_close(&green.with_color_space(SRGB)));

    let blue = c(0.9, 0.0, 0.0, 1.0, P3);
    assert!(c(0.9, 0.0, 0.0003, 1.0, SRGB).is_close(&blue.with_color_space(SRGB)));
}

#[test]
fn is_close() {
    assert!(DlColor::from_argb(0xffaabbcc).is_close(&DlColor::from_argb(0xffaabbcc)));
}

#[test]
fn is_not_close() {
    assert!(!DlColor::from_argb(0xffaabbcc).is_close(&DlColor::from_argb(0xffaabbcd)));
}

#[test]
fn clamp_alpha() {
    assert_eq!(DlColor::ARGB(2.0, 0.0, 0.0, 0.0), DlColor::ARGB(1.0, 0.0, 0.0, 0.0));
    assert_eq!(DlColor::ARGB(-1.0, 0.0, 0.0, 0.0), DlColor::ARGB(0.0, 0.0, 0.0, 0.0));
}
