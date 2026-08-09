//! `music-assistant/airplay-cli` sidecar backend adapter.

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};

use airplay_backend::{AirPlayBackend, BackendError, BackendSession, PcmFormat};
use airplay_core::{AirPlayDevice, ConnectionState, CredentialRef, DeviceId};
use diagnostics::redact;

/// Configuration for launching `airplay-cli`.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct AirplayCliConfig {
    /// Path to the `airplay-cli` executable.
    pub executable: PathBuf,
    /// Directory where pairing credentials are stored.
    pub credential_dir: PathBuf,
    /// Directory where command pipe paths are allocated.
    pub cmdpipe_dir: PathBuf,
    /// Stable DACP id used for HomePod pair setup and pair-verified streaming.
    pub dacp_id: String,
}

impl AirplayCliConfig {
    /// Creates a config after basic path validation.
    pub fn new(
        executable: impl Into<PathBuf>,
        credential_dir: impl Into<PathBuf>,
        cmdpipe_dir: impl Into<PathBuf>,
        dacp_id: impl Into<String>,
    ) -> Result<Self, BackendError> {
        let executable = executable.into();
        if executable.as_os_str().is_empty() {
            return Err(BackendError::InvalidConfig {
                detail: "airplay-cli executable path is empty".to_string(),
            });
        }
        let dacp_id = dacp_id.into();
        if dacp_id.trim().is_empty() {
            return Err(BackendError::InvalidConfig {
                detail: "DACP id is empty".to_string(),
            });
        }

        Ok(Self {
            executable,
            credential_dir: credential_dir.into(),
            cmdpipe_dir: cmdpipe_dir.into(),
            dacp_id,
        })
    }
}

/// Sidecar backend implemented by spawning `airplay-cli`.
#[derive(Clone, Debug)]
pub struct AirplayCliBackend {
    config: AirplayCliConfig,
}

impl AirplayCliBackend {
    /// Creates a backend from launch configuration.
    pub fn new(config: AirplayCliConfig) -> Self {
        Self { config }
    }

    fn credential_file(&self, device_id: &DeviceId) -> PathBuf {
        self.config
            .credential_dir
            .join(format!("{}.auth", safe_path_stem(device_id)))
    }

    fn cmdpipe_file(&self, device_id: &DeviceId) -> PathBuf {
        self.config
            .cmdpipe_dir
            .join(format!("{}.cmdpipe", safe_path_stem(device_id)))
    }

    fn ensure_backend_exists(&self) -> Result<(), BackendError> {
        if !self.config.executable.exists() {
            return Err(BackendError::MissingBackend {
                detail: format!("{} does not exist", self.config.executable.display()),
            });
        }
        Ok(())
    }

    fn pair_args(&self, device: &AirPlayDevice) -> Vec<String> {
        vec![
            "--pair-setup".to_string(),
            device.address.to_string(),
            "--port".to_string(),
            device.port.to_string(),
            "--dacp".to_string(),
            self.config.dacp_id.clone(),
        ]
    }

    fn connect_args(
        &self,
        device: &AirPlayDevice,
        credentials: &str,
        cmdpipe: &Path,
        format: PcmFormat,
    ) -> Vec<String> {
        vec![
            "--protocol".to_string(),
            "airplay2".to_string(),
            "--port".to_string(),
            device.port.to_string(),
            "--auth".to_string(),
            credentials.to_string(),
            "--dacp".to_string(),
            self.config.dacp_id.clone(),
            "--cmdpipe".to_string(),
            cmdpipe.display().to_string(),
            "--samplerate".to_string(),
            format.sample_rate_hz.to_string(),
            "--bitdepth".to_string(),
            format.bits_per_sample.to_string(),
            "--channels".to_string(),
            format.channels.to_string(),
            device.address.to_string(),
        ]
    }
}

fn safe_path_stem(device_id: &DeviceId) -> String {
    device_id
        .as_str()
        .chars()
        .map(|character| {
            if character.is_ascii_alphanumeric() || character == '-' || character == '_' {
                character
            } else {
                '_'
            }
        })
        .collect::<String>()
}

fn extract_credentials(stdout: &str) -> Result<String, BackendError> {
    stdout
        .lines()
        .find_map(|line| line.strip_prefix("CREDENTIALS:").map(str::trim))
        .filter(|credentials| !credentials.is_empty())
        .map(ToOwned::to_owned)
        .ok_or_else(|| BackendError::Process {
            detail: "pair setup completed without CREDENTIALS output".to_string(),
        })
}

fn read_credentials(credential_ref: &CredentialRef) -> Result<String, BackendError> {
    let Some(path) = credential_ref.sidecar_auth_file() else {
        return Err(BackendError::InvalidConfig {
            detail: "airplay-cli backend requires a sidecar auth file credential reference"
                .to_string(),
        });
    };
    let credentials = std::fs::read_to_string(Path::new(path))?;
    let credentials = credentials.trim();
    if credentials.is_empty() {
        return Err(BackendError::InvalidConfig {
            detail: "stored AirPlay credentials are empty".to_string(),
        });
    }
    Ok(credentials.to_string())
}

fn write_credentials(path: &Path, credentials: &str) -> Result<(), BackendError> {
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    std::fs::write(path, credentials)?;
    Ok(())
}

fn safe_command_pipe_note(path: &Path) -> String {
    format!(
        "{} must be created as a platform command pipe before starting airplay-cli",
        path.display()
    )
}

impl AirPlayBackend for AirplayCliBackend {
    fn name(&self) -> &'static str {
        "airplay-cli"
    }

    fn version(&self) -> Result<Option<String>, BackendError> {
        self.ensure_backend_exists()?;
        let output = Command::new(&self.config.executable)
            .arg("--check")
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .output()?;

        if !output.status.success() {
            return Ok(None);
        }

        let stdout = String::from_utf8_lossy(&output.stdout).trim().to_string();
        if stdout.is_empty() {
            Ok(None)
        } else {
            Ok(Some(stdout))
        }
    }

    fn pair(&self, device: &AirPlayDevice) -> Result<CredentialRef, BackendError> {
        self.ensure_backend_exists()?;
        std::fs::create_dir_all(&self.config.credential_dir)?;

        let credential_file = self.credential_file(&device.id);
        let output = Command::new(&self.config.executable)
            .args(self.pair_args(device))
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .output()?;

        if !output.status.success() {
            let stderr = String::from_utf8_lossy(&output.stderr);
            return Err(BackendError::Process {
                detail: redact(&stderr),
            });
        }

        let stdout = String::from_utf8_lossy(&output.stdout);
        let credentials = extract_credentials(&stdout)?;
        write_credentials(&credential_file, &credentials)?;

        CredentialRef::new_sidecar_auth_file(credential_file.to_string_lossy().to_string()).map_err(
            |error| BackendError::InvalidConfig {
                detail: error.to_string(),
            },
        )
    }

    fn connect(
        &self,
        device: &AirPlayDevice,
        credential_ref: &CredentialRef,
        format: PcmFormat,
    ) -> Result<Box<dyn BackendSession>, BackendError> {
        self.ensure_backend_exists()?;
        if format != PcmFormat::S16LE_44100_STEREO {
            return Err(BackendError::InvalidConfig {
                detail: "MVP adapter currently accepts only 44.1 kHz stereo s16le PCM".to_string(),
            });
        }

        std::fs::create_dir_all(&self.config.cmdpipe_dir)?;
        let credentials = read_credentials(credential_ref)?;
        let cmdpipe = self.cmdpipe_file(&device.id);

        let mut child = Command::new(&self.config.executable)
            .args(self.connect_args(device, &credentials, &cmdpipe, format))
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .map_err(|error| BackendError::Process {
                detail: format!("{}: {error}", safe_command_pipe_note(&cmdpipe)),
            })?;

        let stdin = child.stdin.take().ok_or_else(|| BackendError::Process {
            detail: "failed to capture backend stdin".to_string(),
        })?;

        Ok(Box::new(AirplayCliSession {
            device_id: device.id.clone(),
            child,
            stdin,
            state: ConnectionState::Connecting {
                device_id: device.id.clone(),
            },
        }))
    }
}

/// Active `airplay-cli` process session.
pub struct AirplayCliSession {
    device_id: DeviceId,
    child: Child,
    stdin: ChildStdin,
    state: ConnectionState,
}

impl BackendSession for AirplayCliSession {
    fn write_pcm(&mut self, pcm: &[u8]) -> Result<(), BackendError> {
        self.stdin.write_all(pcm)?;
        Ok(())
    }

    fn disconnect(&mut self) -> Result<(), BackendError> {
        self.stdin.flush()?;
        match self.child.try_wait()? {
            Some(_) => {}
            None => {
                self.child.kill()?;
                let _status = self.child.wait()?;
            }
        }
        self.state = ConnectionState::Disconnected;
        Ok(())
    }

    fn connection_state(&self) -> ConnectionState {
        self.state.clone()
    }
}

impl Drop for AirplayCliSession {
    fn drop(&mut self) {
        if matches!(
            self.state,
            ConnectionState::Connected { .. } | ConnectionState::Connecting { .. }
        ) {
            let _ = self.child.kill();
            let _ = self.child.wait();
            self.state = ConnectionState::Failed {
                device_id: Some(self.device_id.clone()),
                reason: "backend session dropped without graceful disconnect".to_string(),
            };
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use airplay_core::DeviceKind;
    use std::net::IpAddr;
    use std::time::SystemTime;

    fn backend() -> Result<AirplayCliBackend, Box<dyn std::error::Error>> {
        let config =
            AirplayCliConfig::new("airplay-cli.exe", "credentials", "cmdpipes", "openpod-dacp")?;
        Ok(AirplayCliBackend::new(config))
    }

    fn device() -> Result<AirPlayDevice, Box<dyn std::error::Error>> {
        Ok(AirPlayDevice {
            id: DeviceId::new("Living Room/HomePod")?,
            name: "Living Room".to_string(),
            kind: DeviceKind::HomePodMini,
            address: "192.168.1.50".parse::<IpAddr>()?,
            port: 7000,
            last_seen: SystemTime::UNIX_EPOCH,
        })
    }

    #[test]
    fn credential_file_sanitizes_device_id() -> Result<(), Box<dyn std::error::Error>> {
        let backend = backend()?;
        let id = DeviceId::new("Living Room/HomePod")?;

        assert_eq!(
            backend.credential_file(&id),
            PathBuf::from("credentials").join("Living_Room_HomePod.auth")
        );
        Ok(())
    }

    #[test]
    fn extracts_credentials_from_pair_setup_output() -> Result<(), Box<dyn std::error::Error>> {
        let output = "Pairing complete\nCREDENTIALS: abc123\n";

        assert_eq!(extract_credentials(output)?, "abc123");
        Ok(())
    }

    #[test]
    fn pair_args_match_airplay_cli_contract() -> Result<(), Box<dyn std::error::Error>> {
        assert_eq!(
            backend()?.pair_args(&device()?),
            vec![
                "--pair-setup",
                "192.168.1.50",
                "--port",
                "7000",
                "--dacp",
                "openpod-dacp"
            ]
        );
        Ok(())
    }

    #[test]
    fn connect_args_match_airplay_cli_contract() -> Result<(), Box<dyn std::error::Error>> {
        assert_eq!(
            backend()?.connect_args(
                &device()?,
                "abc123",
                Path::new("cmdpipes/Living_Room_HomePod.cmdpipe"),
                PcmFormat::S16LE_44100_STEREO,
            ),
            vec![
                "--protocol",
                "airplay2",
                "--port",
                "7000",
                "--auth",
                "abc123",
                "--dacp",
                "openpod-dacp",
                "--cmdpipe",
                "cmdpipes/Living_Room_HomePod.cmdpipe",
                "--samplerate",
                "44100",
                "--bitdepth",
                "16",
                "--channels",
                "2",
                "192.168.1.50",
            ]
        );
        Ok(())
    }
}
