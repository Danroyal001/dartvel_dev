//! Choosing which of a camera's modes to open: tested on any host.

/// Of the modes a camera offers, the largest picture that is not bigger than
/// `limit_width` x `limit_height` (a sensor's 4K mode is slower than the desk can
/// show), or the smallest there is when every mode is bigger.
pub fn best_mode(modes: &[(u32, u32)], limit_width: u32, limit_height: u32) -> Option<usize> {
    let fits = |&(w, h): &(u32, u32)| w <= limit_width && h <= limit_height;
    let pick = modes
        .iter()
        .enumerate()
        .filter(|(_, mode)| fits(mode))
        .max_by_key(|(_, (w, h))| w * h);
    pick.or_else(|| modes.iter().enumerate().min_by_key(|(_, (w, h))| w * h))
        .map(|(index, _)| index)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_biggest_picture_that_fits_is_chosen() {
        let modes = [(640, 480), (1280, 720), (1920, 1080), (3840, 2160)];
        assert_eq!(best_mode(&modes, 1280, 720), Some(1));
        assert_eq!(best_mode(&modes, 1920, 1080), Some(2));
    }

    #[test]
    fn when_nothing_fits_the_smallest_is_the_least_bad() {
        assert_eq!(best_mode(&[(3840, 2160), (2560, 1440)], 1280, 720), Some(1));
    }

    #[test]
    fn a_camera_with_no_modes_has_none_to_choose() {
        assert_eq!(best_mode(&[], 1280, 720), None);
    }

    #[test]
    fn a_wide_mode_that_is_too_tall_does_not_fit() {
        assert_eq!(best_mode(&[(1280, 960), (1024, 576)], 1280, 720), Some(1));
    }
}
