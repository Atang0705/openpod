//! Core AirPlay device and session model used across OpenPod.

use std::fmt;
use std::net::IpAddr;
use std::time::SystemTime;

/// Stable identifier for a discovered AirPlay-capable device.
#[derive(Clone, Debug, Eq, PartialEq, Hash)]
pub struct DeviceId(String);

impl DeviceId {
    /// Creates a device id from a DNS instance name, MAC-derived id, or persisted backend id.
    pub fn new(value: impl Into<String>) -> Result<Self, ModelError> {
        let value = value.into();
        if value.trim().is_empty() {
            return Err(ModelError::EmptyDeviceId);
        }
        Ok(Self(value))
    }

    /// Returns the raw stable identifier.
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

/// Device families supported by the MVP.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum DeviceKind {
    /// Apple HomePod.
    HomePod,
    /// Apple HomePod mini.
    HomePodMini,
    /// Apple TV, supported on a best-effort basis.
    AppleTv,
    /// Any other AirPlay target. Out of scope for MVP streaming.
    Unsupported,
}

/// A discovered AirPlay target.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct AirPlayDevice {
    /// Stable id.
    pub id: DeviceId,
    /// User-visible device name.
    pub name: String,
    /// MVP device family classification.
    pub kind: DeviceKind,
    /// Last observed IP address.
    pub address: IpAddr,
    /// RAOP/AirPlay service port.
    pub port: u16,
    /// Last discovery timestamp.
    pub last_seen: SystemTime,
}

impl AirPlayDevice {
    /// Returns true when this target is supported by the MVP.
    pub fn is_mvp_target(&self) -> bool {
        matches!(self.kind, DeviceKind::HomePod | DeviceKind::HomePodMini)
    }
}

/// Pairing state for a single device.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum PairingState {
    /// The app has not attempted pairing.
    NotPaired,
    /// Pairing is currently in progress.
    Pairing,
    /// Pairing credentials exist and may be reused.
    Paired {
        /// Reference to stored credentials.
        credential_ref: CredentialRef,
    },
    /// Pairing failed with a redacted reason.
    Failed {
        /// Redacted failure reason.
        reason: String,
    },
}

/// Reference to credentials stored outside normal logs/config files.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum CredentialRef {
    /// Key for credentials stored in Windows Credential Manager.
    WindowsCredentialKey {
        /// Credential Manager key.
        key: String,
    },
    /// File path used by the temporary sidecar feasibility backend.
    SidecarAuthFile {
        /// Sidecar auth file path.
        path: String,
    },
}

impl CredentialRef {
    /// Creates a credential reference for Windows Credential Manager.
    pub fn new_windows_key(value: impl Into<String>) -> Result<Self, ModelError> {
        Ok(Self::WindowsCredentialKey {
            key: validate_credential_ref(value)?,
        })
    }

    /// Creates a file-backed credential reference for the sidecar spike.
    pub fn new_sidecar_auth_file(value: impl Into<String>) -> Result<Self, ModelError> {
        Ok(Self::SidecarAuthFile {
            path: validate_credential_ref(value)?,
        })
    }

    /// Returns the credential reference string.
    pub fn as_str(&self) -> &str {
        match self {
            Self::WindowsCredentialKey { key } => key,
            Self::SidecarAuthFile { path } => path,
        }
    }

    /// Returns the sidecar auth file path when this reference is file-backed.
    pub fn sidecar_auth_file(&self) -> Option<&str> {
        match self {
            Self::WindowsCredentialKey { .. } => None,
            Self::SidecarAuthFile { path } => Some(path),
        }
    }
}

fn validate_credential_ref(value: impl Into<String>) -> Result<String, ModelError> {
    let value = value.into();
    if value.trim().is_empty() {
        return Err(ModelError::EmptyCredentialRef);
    }
    Ok(value)
}

/// Streaming connection state.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum ConnectionState {
    /// No backend process is connected.
    Disconnected,
    /// Backend process is starting or negotiating.
    Connecting {
        /// Target device id.
        device_id: DeviceId,
    },
    /// Audio is connected to the selected target.
    Connected {
        /// Target device id.
        device_id: DeviceId,
    },
    /// The backend is reconnecting after a transient failure.
    Reconnecting {
        /// Target device id.
        device_id: DeviceId,
        /// One-based reconnect attempt number.
        attempt: u32,
    },
    /// The connection failed.
    Failed {
        /// Target device id when known.
        device_id: Option<DeviceId>,
        /// Redacted failure reason.
        reason: String,
    },
}

/// Errors raised by core model validation.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum ModelError {
    /// Device ids must not be empty.
    EmptyDeviceId,
    /// Credential references must not be empty.
    EmptyCredentialRef,
}

impl fmt::Display for ModelError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::EmptyDeviceId => f.write_str("device id must not be empty"),
            Self::EmptyCredentialRef => f.write_str("credential reference must not be empty"),
        }
    }
}

impl std::error::Error for ModelError {}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_empty_device_id() {
        assert_eq!(DeviceId::new("  "), Err(ModelError::EmptyDeviceId));
    }

    #[test]
    fn identifies_mvp_targets() -> Result<(), Box<dyn std::error::Error>> {
        let id = DeviceId::new("living-room")?;
        let device = AirPlayDevice {
            id,
            name: "Living Room".to_string(),
            kind: DeviceKind::HomePodMini,
            address: "127.0.0.1".parse()?,
            port: 7000,
            last_seen: SystemTime::UNIX_EPOCH,
        };

        assert!(device.is_mvp_target());
        Ok(())
    }
}
