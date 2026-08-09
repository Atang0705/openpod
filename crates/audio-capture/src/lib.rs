//! Audio capture interfaces for Windows default-output loopback capture.

use std::fmt;
use std::time::Duration;

use airplay_backend::PcmFormat;

/// Captured PCM packet.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct AudioPacket {
    /// PCM bytes.
    pub bytes: Vec<u8>,
    /// Capture timestamp relative to stream start.
    pub timestamp: Duration,
}

/// State reported by a capture source.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum CaptureStatus {
    /// Capture has not started.
    Idle,
    /// Capture is active.
    Capturing {
        /// PCM format emitted by capture.
        format: PcmFormat,
    },
    /// Capture stopped.
    Stopped,
    /// Capture failed.
    Failed {
        /// Redacted failure reason.
        reason: String,
    },
}

/// Interface for audio capture implementations.
pub trait AudioCapture {
    /// Starts capture.
    fn start(&mut self) -> Result<PcmFormat, CaptureError>;

    /// Reads the next PCM packet.
    fn read_packet(&mut self) -> Result<Option<AudioPacket>, CaptureError>;

    /// Stops capture.
    fn stop(&mut self) -> Result<(), CaptureError>;

    /// Returns the latest status.
    fn status(&self) -> CaptureStatus;
}

/// Placeholder for the Windows WASAPI implementation.
#[derive(Clone, Debug)]
pub struct WasapiLoopbackCapture {
    status: CaptureStatus,
}

impl WasapiLoopbackCapture {
    /// Creates a capture instance for the Windows default output device.
    pub fn default_output() -> Self {
        Self {
            status: CaptureStatus::Idle,
        }
    }
}

impl AudioCapture for WasapiLoopbackCapture {
    fn start(&mut self) -> Result<PcmFormat, CaptureError> {
        Err(CaptureError::Unsupported {
            detail: "WASAPI implementation is the next MVP spike".to_string(),
        })
    }

    fn read_packet(&mut self) -> Result<Option<AudioPacket>, CaptureError> {
        Ok(None)
    }

    fn stop(&mut self) -> Result<(), CaptureError> {
        self.status = CaptureStatus::Stopped;
        Ok(())
    }

    fn status(&self) -> CaptureStatus {
        self.status.clone()
    }
}

/// Capture failure.
#[derive(Debug)]
pub enum CaptureError {
    /// Capture backend is not implemented on this platform/build.
    Unsupported {
        /// Redacted error detail.
        detail: String,
    },
    /// Device could not be opened.
    Device {
        /// Redacted error detail.
        detail: String,
    },
    /// Capture I/O failed.
    Io {
        /// Redacted error detail.
        detail: String,
    },
}

impl fmt::Display for CaptureError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Unsupported { detail } => write!(f, "unsupported capture backend: {detail}"),
            Self::Device { detail } => write!(f, "capture device error: {detail}"),
            Self::Io { detail } => write!(f, "capture I/O error: {detail}"),
        }
    }
}

impl std::error::Error for CaptureError {}
