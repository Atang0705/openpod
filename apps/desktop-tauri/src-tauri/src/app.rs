//! Settings and launch model for the OpenPod desktop wrapper.

use std::collections::BTreeMap;
use std::env;
use std::fmt;
use std::net::IpAddr;
use std::path::{Path, PathBuf};

/// Default HomePod RTSP port used by the MVP.
pub const DEFAULT_HOMEPOD_PORT: u16 = 7000;

/// Default DACP id used by the proven transient AirPlay 2 path.
pub const DEFAULT_DACP_ID: &str = "openpod-test-001";

/// App settings persisted between runs.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct AppSettings {
    /// HomePod or HomePod mini IP address.
    pub homepod_ip: IpAddr,
    /// AirPlay service port.
    pub homepod_port: u16,
    /// PCM sample rate sent to the backend.
    pub sample_rate_hz: u32,
    /// Requested AirPlay lead/latency value.
    pub latency_ms: u32,
    /// Capture stream buffer frame count, or `default`.
    pub capture_buffer_frames: CaptureBufferFrames,
    /// DACP id sent to the AirPlay backend.
    pub dacp_id: String,
    /// Optional cliairplay backend override.
    pub cliairplay_bin: Option<PathBuf>,
    /// Project root containing `scripts/` and `target/`.
    pub project_root: PathBuf,
}

impl AppSettings {
    /// Creates settings matching the current proven HomePod test path.
    pub fn defaults(project_root: PathBuf) -> Result<Self, AppError> {
        Ok(Self {
            homepod_ip: "192.168.50.237".parse().map_err(|error| {
                AppError::InvalidConfig(format!("default HomePod IP is invalid: {error}"))
            })?,
            homepod_port: DEFAULT_HOMEPOD_PORT,
            sample_rate_hz: 44_100,
            latency_ms: 500,
            capture_buffer_frames: CaptureBufferFrames::Default,
            dacp_id: DEFAULT_DACP_ID.to_string(),
            cliairplay_bin: Some(project_root.join("work/backend/cliairplay-lowlatency-500ms")),
            project_root,
        })
    }

    /// Loads settings from key-value text. Missing keys keep default values.
    pub fn from_kv_text(project_root: PathBuf, text: &str) -> Result<Self, AppError> {
        let mut settings = Self::defaults(project_root)?;

        for (line_number, raw_line) in text.lines().enumerate() {
            let line = raw_line.trim().trim_start_matches('\u{feff}');
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let Some((key, value)) = line.split_once('=') else {
                return Err(AppError::InvalidConfig(format!(
                    "line {} must use key=value",
                    line_number + 1
                )));
            };
            settings.set_value(key.trim(), value.trim())?;
        }

        settings.validate()?;
        Ok(settings)
    }

    /// Serializes settings as stable key-value text.
    pub fn to_kv_text(&self) -> String {
        let mut values = BTreeMap::new();
        values.insert("homepod_ip", self.homepod_ip.to_string());
        values.insert("homepod_port", self.homepod_port.to_string());
        values.insert("sample_rate_hz", self.sample_rate_hz.to_string());
        values.insert("latency_ms", self.latency_ms.to_string());
        values.insert(
            "capture_buffer_frames",
            self.capture_buffer_frames.to_string(),
        );
        values.insert("dacp_id", self.dacp_id.clone());
        values.insert(
            "cliairplay_bin",
            self.cliairplay_bin
                .as_ref()
                .map(|path| path.display().to_string())
                .unwrap_or_default(),
        );
        values.insert("project_root", self.project_root.display().to_string());

        values
            .into_iter()
            .map(|(key, value)| format!("{key}={value}\n"))
            .collect()
    }

    /// Applies one setting value.
    pub fn set_value(&mut self, key: &str, value: &str) -> Result<(), AppError> {
        match key {
            "homepod_ip" => {
                self.homepod_ip = value.parse().map_err(|error| {
                    AppError::InvalidConfig(format!("homepod_ip is invalid: {error}"))
                })?;
            }
            "homepod_port" => {
                self.homepod_port = parse_u16("homepod_port", value)?;
            }
            "sample_rate_hz" => {
                self.sample_rate_hz = parse_u32("sample_rate_hz", value)?;
            }
            "latency_ms" => {
                self.latency_ms = parse_u32("latency_ms", value)?;
            }
            "capture_buffer_frames" => {
                self.capture_buffer_frames = CaptureBufferFrames::parse(value)?;
            }
            "dacp_id" => {
                self.dacp_id = value.to_string();
            }
            "cliairplay_bin" => {
                self.cliairplay_bin = if value.is_empty() {
                    None
                } else {
                    Some(PathBuf::from(value))
                };
            }
            "project_root" => {
                self.project_root = PathBuf::from(value);
            }
            _ => {
                return Err(AppError::InvalidConfig(format!(
                    "unknown setting key: {key}"
                )));
            }
        }
        self.validate()
    }

    /// Validates user-editable settings.
    pub fn validate(&self) -> Result<(), AppError> {
        if self.homepod_port == 0 {
            return Err(AppError::InvalidConfig(
                "homepod_port must be greater than 0".to_string(),
            ));
        }
        if self.sample_rate_hz == 0 {
            return Err(AppError::InvalidConfig(
                "sample_rate_hz must be greater than 0".to_string(),
            ));
        }
        if self.latency_ms == 0 {
            return Err(AppError::InvalidConfig(
                "latency_ms must be greater than 0".to_string(),
            ));
        }
        if self.dacp_id.trim().is_empty() {
            return Err(AppError::InvalidConfig(
                "dacp_id must not be empty".to_string(),
            ));
        }
        Ok(())
    }

    /// Builds the WSL launch command used by the app.
    pub fn wsl_launch(&self) -> WslLaunch {
        let script = self
            .project_root
            .join("scripts/wsl-homepod-system-audio.sh");
        let backend = self.cliairplay_bin.clone();
        let mut bash = String::new();
        bash.push_str("cd ");
        bash.push_str(&shell_quote(&windows_to_wsl_path(&self.project_root)));
        bash.push_str(" && ");
        if let Some(path) = &backend {
            bash.push_str("CLIAIRPLAY_BIN=");
            bash.push_str(&shell_quote(&windows_to_wsl_path(path)));
            bash.push(' ');
        }
        bash.push_str("OPENPOD_DACP_ID=");
        bash.push_str(&shell_quote(&self.dacp_id));
        bash.push(' ');
        bash.push_str("OPENPOD_HOMEPOD_PORT=");
        bash.push_str(&shell_quote(&self.homepod_port.to_string()));
        bash.push(' ');
        bash.push_str(&shell_quote(&windows_to_wsl_path(&script)));
        bash.push(' ');
        bash.push_str(&shell_quote(&self.homepod_ip.to_string()));
        bash.push(' ');
        bash.push_str(&shell_quote(&self.sample_rate_hz.to_string()));
        bash.push(' ');
        bash.push_str(&shell_quote(&self.latency_ms.to_string()));
        bash.push(' ');
        bash.push_str(&shell_quote(&self.capture_buffer_frames.to_string()));

        WslLaunch {
            program: "wsl".to_string(),
            args: vec!["bash".to_string(), "-lc".to_string(), bash],
        }
    }

    /// Builds the WSL command that gracefully disconnects the active stream.
    pub fn wsl_stop(&self) -> WslLaunch {
        let bash = "if [[ -p /tmp/openpod-homepod.cmdpipe ]]; then printf 'ACTION=DISCONNECT\\n' > /tmp/openpod-homepod.cmdpipe; else echo 'OpenPod command pipe is not active' >&2; exit 2; fi";

        WslLaunch {
            program: "wsl".to_string(),
            args: vec!["bash".to_string(), "-lc".to_string(), bash.to_string()],
        }
    }
}

/// Capture buffer setting.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum CaptureBufferFrames {
    /// Let the capture backend choose its default.
    Default,
    /// Explicit frame count.
    Frames(u32),
}

impl CaptureBufferFrames {
    fn parse(value: &str) -> Result<Self, AppError> {
        if value.eq_ignore_ascii_case("default") {
            return Ok(Self::Default);
        }
        Ok(Self::Frames(parse_u32("capture_buffer_frames", value)?))
    }
}

impl fmt::Display for CaptureBufferFrames {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Default => f.write_str("default"),
            Self::Frames(value) => write!(f, "{value}"),
        }
    }
}

/// Command to launch WSL streaming.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct WslLaunch {
    /// Executable name.
    pub program: String,
    /// Command arguments.
    pub args: Vec<String>,
}

/// App-level error.
#[derive(Debug)]
pub enum AppError {
    /// Config values are invalid.
    InvalidConfig(String),
    /// Filesystem I/O failed.
    Io(std::io::Error),
}

impl fmt::Display for AppError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidConfig(detail) => f.write_str(detail),
            Self::Io(error) => write!(f, "{error}"),
        }
    }
}

impl std::error::Error for AppError {}

impl From<std::io::Error> for AppError {
    fn from(value: std::io::Error) -> Self {
        Self::Io(value)
    }
}

/// Returns the default settings path.
pub fn default_settings_path() -> PathBuf {
    match env::var_os("APPDATA") {
        Some(appdata) => PathBuf::from(appdata).join("OpenPod/settings.properties"),
        None => PathBuf::from("openpod-settings.properties"),
    }
}

/// Finds the project root from current directory or the executable path.
pub fn discover_project_root() -> Result<PathBuf, AppError> {
    if let Ok(exe) = env::current_exe() {
        for ancestor in exe.ancestors() {
            if looks_like_project_root(ancestor) {
                return Ok(ancestor.to_path_buf());
            }
        }
    }
    if let Ok(current_dir) = env::current_dir() {
        if looks_like_project_root(&current_dir) {
            return Ok(current_dir);
        }
    }
    env::current_dir().map_err(AppError::Io)
}

/// Reads settings from disk, creating defaults when missing.
pub fn load_or_create_settings(path: &Path) -> Result<AppSettings, AppError> {
    let project_root = discover_project_root()?;
    if !path.exists() {
        let settings = AppSettings::defaults(project_root)?;
        save_settings(path, &settings)?;
        return Ok(settings);
    }

    let text = std::fs::read_to_string(path)?;
    AppSettings::from_kv_text(project_root, &text)
}

/// Saves settings to disk.
pub fn save_settings(path: &Path, settings: &AppSettings) -> Result<(), AppError> {
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    std::fs::write(path, settings.to_kv_text())?;
    Ok(())
}

fn looks_like_project_root(path: &Path) -> bool {
    path.join("scripts/wsl-homepod-system-audio.sh").is_file()
        && (path.join("Cargo.toml").is_file() || path.join("bin/openpod-desktop.exe").is_file())
}

fn parse_u32(key: &str, value: &str) -> Result<u32, AppError> {
    value
        .parse()
        .map_err(|error| AppError::InvalidConfig(format!("{key} is invalid: {error}")))
}

fn parse_u16(key: &str, value: &str) -> Result<u16, AppError> {
    value
        .parse()
        .map_err(|error| AppError::InvalidConfig(format!("{key} is invalid: {error}")))
}

fn windows_to_wsl_path(path: &Path) -> String {
    let raw = path.display().to_string().replace('\\', "/");
    let bytes = raw.as_bytes();
    if bytes.len() >= 3 && bytes[1] == b':' && bytes[2] == b'/' {
        let drive = (bytes[0] as char).to_ascii_lowercase();
        format!("/mnt/{drive}/{}", &raw[3..])
    } else {
        raw
    }
}

fn shell_quote(value: &str) -> String {
    format!("'{}'", value.replace('\'', "'\\''"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_partial_settings_with_defaults() -> Result<(), Box<dyn std::error::Error>> {
        let settings = AppSettings::from_kv_text(
            PathBuf::from("C:/repo"),
            "homepod_ip=192.168.50.237\nlatency_ms=350\ncapture_buffer_frames=256\n",
        )?;

        assert_eq!(settings.homepod_ip.to_string(), "192.168.50.237");
        assert_eq!(settings.sample_rate_hz, 44_100);
        assert_eq!(settings.latency_ms, 350);
        assert_eq!(
            settings.capture_buffer_frames,
            CaptureBufferFrames::Frames(256)
        );
        Ok(())
    }

    #[test]
    fn rejects_unknown_setting_key() {
        let result = AppSettings::from_kv_text(PathBuf::from("C:/repo"), "unknown=value\n");

        assert!(result.is_err());
    }

    #[test]
    fn accepts_utf8_bom_in_settings_file() -> Result<(), Box<dyn std::error::Error>> {
        let settings = AppSettings::from_kv_text(
            PathBuf::from("C:/repo"),
            "\u{feff}latency_ms=450\nhomepod_ip=192.168.50.237\n",
        )?;

        assert_eq!(settings.latency_ms, 450);
        Ok(())
    }

    #[test]
    fn builds_wsl_launch_with_backend_override() -> Result<(), Box<dyn std::error::Error>> {
        let mut settings =
            AppSettings::defaults(PathBuf::from("C:/Users/eric7/Documents/Codex/openpod"))?;
        settings.cliairplay_bin = Some(PathBuf::from("C:/Users/eric7/openpod/backend"));

        let launch = settings.wsl_launch();

        assert_eq!(launch.program, "wsl");
        assert_eq!(launch.args[0], "bash");
        assert!(launch.args[2].contains("/mnt/c/Users/eric7/openpod/backend"));
        assert!(launch.args[2].contains("OPENPOD_HOMEPOD_PORT='7000'"));
        assert!(launch.args[2].contains("192.168.50.237"));
        assert!(launch.args[2].contains("500"));
        Ok(())
    }

    #[test]
    fn builds_wsl_stop_command() -> Result<(), Box<dyn std::error::Error>> {
        let settings = AppSettings::defaults(PathBuf::from("C:/repo"))?;
        let launch = settings.wsl_stop();

        assert_eq!(launch.program, "wsl");
        assert!(launch.args[2].contains("ACTION=DISCONNECT"));
        assert!(launch.args[2].contains("/tmp/openpod-homepod.cmdpipe"));
        Ok(())
    }
}
