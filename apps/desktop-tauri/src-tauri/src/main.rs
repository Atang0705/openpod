//! OpenPod desktop wrapper entry point.

mod app;

use std::env;
use std::path::PathBuf;
use std::process::{Command, Stdio};

use app::{default_settings_path, load_or_create_settings, save_settings, AppSettings};

fn main() {
    if let Err(error) = run() {
        eprintln!("error: {error}");
        std::process::exit(1);
    }
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = env::args().skip(1).collect::<Vec<_>>();
    let settings_path = take_option_value(&mut args, "--config")
        .map(PathBuf::from)
        .unwrap_or_else(default_settings_path);
    let command = args.first().map(String::as_str).unwrap_or("help");

    match command {
        "init" => {
            let settings = load_or_create_settings(&settings_path)?;
            save_settings(&settings_path, &settings)?;
            println!("Settings: {}", settings_path.display());
        }
        "show" => {
            let settings = load_or_create_settings(&settings_path)?;
            print!("{}", settings.to_kv_text());
        }
        "set" => {
            if args.len() != 3 {
                return Err("usage: openpod-desktop set <key> <value>".into());
            }
            let mut settings = load_or_create_settings(&settings_path)?;
            settings.set_value(&args[1], &args[2])?;
            save_settings(&settings_path, &settings)?;
            println!("Updated {}", args[1]);
        }
        "command" => {
            let settings = load_or_create_settings(&settings_path)?;
            let launch = settings.wsl_launch();
            println!("{} {}", launch.program, shell_join(&launch.args));
        }
        "start" => {
            let detach = args.iter().any(|arg| arg == "--detach");
            let settings = load_or_create_settings(&settings_path)?;
            start_streaming(&settings, detach)?;
        }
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
    let launch = settings.wsl_stop();
    let status = Command::new(&launch.program).args(&launch.args).status()?;

    if !status.success() {
        return Err(format!("stop command exited with {status}").into());
    }

    println!("Stop requested.");
    Ok(())
}

fn start_streaming(settings: &AppSettings, detach: bool) -> Result<(), Box<dyn std::error::Error>> {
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
    let index = args.iter().position(|arg| arg == name)?;
    args.remove(index);
    if index < args.len() {
        Some(args.remove(index))
    } else {
        None
    }
}

fn shell_join(args: &[String]) -> String {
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
