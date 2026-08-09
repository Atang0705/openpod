//! Compatibility helpers for interpreting AirPlay discovery metadata.
//!
//! This crate intentionally contains only independently written helpers for now.
//! Any imported or adapted upstream code must pass license review first.

use airplay_core::DeviceKind;

/// Classifies a device from AirPlay/mDNS model metadata.
pub fn classify_model(model: &str) -> DeviceKind {
    let normalized = model.to_ascii_lowercase();

    if normalized.contains("homepod") && normalized.contains("mini") {
        DeviceKind::HomePodMini
    } else if normalized.contains("homepod") {
        DeviceKind::HomePod
    } else if normalized.contains("appletv") || normalized.contains("apple tv") {
        DeviceKind::AppleTv
    } else {
        DeviceKind::Unsupported
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classifies_homepod_models() {
        assert_eq!(classify_model("HomePod mini"), DeviceKind::HomePodMini);
        assert_eq!(classify_model("HomePod"), DeviceKind::HomePod);
        assert_eq!(classify_model("AppleTV6,2"), DeviceKind::AppleTv);
    }
}
