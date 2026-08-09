//! Backend abstraction for streaming PCM audio to AirPlay devices.

use std::fmt;
use std::io;

use airplay_core::{AirPlayDevice, ConnectionState, CredentialRef, DeviceId};

/// PCM format accepted by a backend stream.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct PcmFormat {
    /// Samples per second.
    pub sample_rate_hz: u32,
    /// Channel count.
    pub channels: u16,
    /// Bits per sample.
    pub bits_per_sample: u16,
}

impl PcmFormat {
    /// `airplay-cli`'s common raw PCM input format.
    pub const S16LE_44100_STEREO: Self = Self {
        sample_rate_hz: 44_100,
        channels: 2,
        bits_per_sample: 16,
    };
}

/// Runtime backend events emitted to UI and diagnostics.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum BackendEvent {
    /// Backend process or native sender is starting.
    Starting {
        /// Target device id.
        device_id: DeviceId,
    },
    /// Backend reports connection progress.
    Status {
        /// Redacted backend status message.
        message: String,
    },
    /// Backend accepted audio.
    Streaming {
        /// Target device id.
        device_id: DeviceId,
    },
    /// Backend ended normally.
    Stopped,
    /// Backend failed with a redacted reason.
    Failed {
        /// Redacted failure reason.
        reason: String,
    },
}

/// Handle returned after a backend starts.
pub trait BackendSession {
    /// Writes PCM frames in the format negotiated at start time.
    fn write_pcm(&mut self, pcm: &[u8]) -> Result<(), BackendError>;

    /// Requests a graceful disconnect.
    fn disconnect(&mut self) -> Result<(), BackendError>;

    /// Returns the latest known connection state.
    fn connection_state(&self) -> ConnectionState;
}

/// Interface implemented by all AirPlay backends.
pub trait AirPlayBackend {
    /// Backend display name.
    fn name(&self) -> &'static str;

    /// Backend version if available.
    fn version(&self) -> Result<Option<String>, BackendError>;

    /// Starts pairing for a discovered device.
    fn pair(&self, device: &AirPlayDevice) -> Result<CredentialRef, BackendError>;

    /// Starts streaming to a paired device.
    fn connect(
        &self,
        device: &AirPlayDevice,
        credential_ref: &CredentialRef,
        format: PcmFormat,
    ) -> Result<Box<dyn BackendSession>, BackendError>;
}

/// Backend-level error.
#[derive(Debug)]
pub enum BackendError {
    /// Backend executable or native sender dependency is missing.
    MissingBackend {
        /// Redacted error detail.
        detail: String,
    },
    /// Invalid configuration.
    InvalidConfig {
        /// Redacted error detail.
        detail: String,
    },
    /// Process failed.
    Process {
        /// Redacted error detail.
        detail: String,
    },
    /// I/O failed.
    Io {
        /// Source I/O error.
        source: io::Error,
    },
}

impl fmt::Display for BackendError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::MissingBackend { detail } => write!(f, "missing backend: {detail}"),
            Self::InvalidConfig { detail } => write!(f, "invalid backend config: {detail}"),
            Self::Process { detail } => write!(f, "backend process failed: {detail}"),
            Self::Io { source } => write!(f, "backend I/O failed: {source}"),
        }
    }
}

impl std::error::Error for BackendError {}

impl From<io::Error> for BackendError {
    fn from(value: io::Error) -> Self {
        Self::Io { source: value }
    }
}
