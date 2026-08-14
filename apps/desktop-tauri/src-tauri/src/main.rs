//! OpenPod desktop wrapper entry point.

mod app;

use std::env;
use std::path::PathBuf;
use std::process::{Command, Stdio};

use app::{default_settings_path, load_or_create_settings, save_settings, AppSettings};

// 中文說明：
// 這個 binary 是目前 GUI 與 portable 版共同呼叫的控制核心。
// 它不直接處理音訊資料，而是負責讀寫設定、產生 WSL 串流命令、
// 啟動串流程序，以及透過 cmdpipe 發送停止命令。
fn main() {
    if let Err(error) = run() {
        eprintln!("error: {error}");
        std::process::exit(1);
    }
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    // 先解析全域參數。`--config` 讓 portable ZIP 可以把設定固定放在
    // 解壓縮目錄的 config/settings.properties，而不是使用者 AppData。
    let mut args = env::args().skip(1).collect::<Vec<_>>();
    let settings_path = take_option_value(&mut args, "--config")
        .map(PathBuf::from)
        .unwrap_or_else(default_settings_path);
    let command = args.first().map(String::as_str).unwrap_or("help");

    match command {
        // 建立設定檔；若設定檔已存在，會讀取並重新存回目前格式。
        "init" => {
            let settings = load_or_create_settings(&settings_path)?;
            save_settings(&settings_path, &settings)?;
            println!("Settings: {}", settings_path.display());
        }
        // 將設定以 key=value 形式輸出，GUI 會用這個命令載入欄位。
        "show" => {
            let settings = load_or_create_settings(&settings_path)?;
            print!("{}", settings.to_kv_text());
        }
        // 更新單一設定。所有欄位驗證集中在 app.rs 的 AppSettings。
        "set" => {
            if args.len() != 3 {
                return Err("usage: openpod-desktop set <key> <value>".into());
            }
            let mut settings = load_or_create_settings(&settings_path)?;
            settings.set_value(&args[1], &args[2])?;
            save_settings(&settings_path, &settings)?;
            println!("Updated {}", args[1]);
        }
        // 只列印實際 WSL 命令，不啟動串流；用於 GUI 的 Command 按鈕與診斷。
        "command" => {
            let settings = load_or_create_settings(&settings_path)?;
            let launch = settings.wsl_launch();
            println!("{} {}", launch.program, shell_join(&launch.args));
        }
        // 啟動串流。預設會等待 WSL 程序結束；GUI 使用 --detach 背景啟動。
        "start" => {
            let detach = args.iter().any(|arg| arg == "--detach");
            let settings = load_or_create_settings(&settings_path)?;
            start_streaming(&settings, detach)?;
        }
        // 對 WSL cmdpipe 寫入 ACTION=DISCONNECT，讓 backend 正常中斷。
        "stop" => {
            let settings = load_or_create_settings(&settings_path)?;
            stop_streaming(&settings)?;
        }
        "help" | "-h" | "--help" => print_help(),
        _ => {
            return Err(format!("unknown command: {command}").into());
        }
    }

    Ok(())
}

fn stop_streaming(settings: &AppSettings) -> Result<(), Box<dyn std::error::Error>> {
    // 停止命令不殺程序；它透過 backend 的 command pipe 走正常斷線路徑。
    let launch = settings.wsl_stop();
    let status = Command::new(&launch.program).args(&launch.args).status()?;

    if !status.success() {
        return Err(format!("stop command exited with {status}").into());
    }

    println!("Stop requested.");
    Ok(())
}

fn start_streaming(settings: &AppSettings, detach: bool) -> Result<(), Box<dyn std::error::Error>> {
    // 這裡只負責啟動 WSL。實際音訊擷取與 AirPlay 傳輸在 bash 腳本中完成。
    let launch = settings.wsl_launch();
    println!(
        "Starting OpenPod: {} Hz, latency {} ms, buffer {}, target {}:{}",
        settings.sample_rate_hz,
        settings.latency_ms,
        settings.capture_buffer_frames,
        settings.homepod_ip,
        settings.homepod_port
    );

    let mut child = Command::new(&launch.program)
        .args(&launch.args)
        .stdin(Stdio::null())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit())
        .spawn()?;

    if detach {
        println!("OpenPod started in background. Windows PID: {}", child.id());
        return Ok(());
    }

    let status = child.wait()?;
    if !status.success() {
        return Err(format!("streaming process exited with {status}").into());
    }

    Ok(())
}

fn take_option_value(args: &mut Vec<String>, name: &str) -> Option<String> {
    // 簡單的參數剝離工具，用來支援 `--config <path>` 這種全域參數。
    let index = args.iter().position(|arg| arg == name)?;
    args.remove(index);
    if index < args.len() {
        Some(args.remove(index))
    } else {
        None
    }
}

fn shell_join(args: &[String]) -> String {
    // 用於顯示診斷命令，不用於真正執行；真正執行時仍走 Command args。
    args.iter()
        .map(|arg| {
            if arg.contains(' ') {
                format!("\"{}\"", arg.replace('"', "\\\""))
            } else {
                arg.clone()
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn print_help() {
    println!(
        "OpenPod desktop MVP\n\
\n\
Usage:\n\
  openpod-desktop init [--config <path>]\n\
  openpod-desktop show [--config <path>]\n\
  openpod-desktop set <key> <value> [--config <path>]\n\
  openpod-desktop command [--config <path>]\n\
  openpod-desktop start [--detach] [--config <path>]\n\
  openpod-desktop stop [--config <path>]\n\
\n\
Settings keys:\n\
  homepod_ip, homepod_port, sample_rate_hz, latency_ms,\n\
  capture_buffer_frames, dacp_id, cliairplay_bin, project_root"
    );
}
