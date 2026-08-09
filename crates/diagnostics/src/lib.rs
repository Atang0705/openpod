//! Diagnostics events and redaction helpers.

use std::time::SystemTime;

use airplay_backend::PcmFormat;
use airplay_core::{DeviceId, DeviceKind};

/// A redacted diagnostics event safe to export.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct DiagnosticEvent {
    /// Event timestamp.
    pub timestamp: SystemTime,
    /// Event kind.
    pub kind: DiagnosticKind,
}

/// Diagnostic categories required by the MVP.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum DiagnosticKind {
    /// App lifecycle event.
    App {
        /// OpenPod app version.
        version: String,
    },
    /// Backend process event.
    Backend {
        /// Backend version when known.
        version: Option<String>,
        /// Redacted backend message.
        message: String,
    },
    /// Device discovery event.
    Discovery {
        /// Discovered device id.
        device_id: DeviceId,
        /// User-visible device name.
        name: String,
        /// Device family classification.
        kind: DeviceKind,
    },
    /// Pairing state changed.
    Pairing {
        /// Target device id.
        device_id: DeviceId,
        /// Redacted pairing message.
        message: String,
    },
    /// Capture format changed.
    CaptureFormat {
        /// Current PCM capture format.
        format: PcmFormat,
    },
    /// Reconnect attempt.
    Reconnect {
        /// Target device id.
        device_id: DeviceId,
        /// One-based reconnect attempt number.
        attempt: u32,
    },
    /// Redacted error code/message.
    Error {
        /// Stable error code.
        code: String,
        /// Redacted error message.
        message: String,
    },
}

/// Redacts sensitive fields from logs before export.
pub fn redact(input: &str) -> String {
    input
        .lines()
        .map(|line| {
            let lower = line.to_ascii_lowercase();
            if lower.contains("credential")
                || lower.contains("private key")
                || lower.contains("password")
                || lower.contains("auth")
            {
                "[redacted]"
            } else {
                line
            }
        })
        .collect::<Vec<_>>()
        .join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn redacts_credentials() {
        assert_eq!(redact("hello\ncredential=abc"), "hello\n[redacted]");
    }
}
