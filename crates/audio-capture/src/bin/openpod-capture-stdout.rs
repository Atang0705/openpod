//! Captures the Windows default output device and writes interleaved s16le PCM to stdout.

use std::error::Error;
use std::io::{self, Write};
use std::sync::mpsc;
use std::time::Duration;

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{BufferSize, SampleFormat, StreamConfig};

fn main() -> Result<(), Box<dyn Error>> {
    let host = cpal::default_host();
    let device = host
        .default_output_device()
        .ok_or("no default output device available")?;
    let supported_config = device.default_output_config()?;
    let sample_format = supported_config.sample_format();
    let mut config = supported_config.config();

    if std::env::args().any(|arg| arg == "--print-sample-rate") {
        println!("{}", config.sample_rate.0);
        return Ok(());
    }

    let output_sample_rate = requested_sample_rate()?.unwrap_or(44_100);
    if let Some(buffer_frames) = requested_buffer_frames()? {
        config.buffer_size = BufferSize::Fixed(buffer_frames);
    }

    eprintln!(
        "[openpod-capture] device=\"{}\" input_sample_rate={} output_sample_rate={} channels={} buffer={:?} format={:?}",
        device.name()?,
        config.sample_rate.0,
        output_sample_rate,
        config.channels,
        config.buffer_size,
        sample_format
    );

    let (sender, receiver) = mpsc::sync_channel::<Vec<u8>>(8);

    let stream = match sample_format {
        SampleFormat::F32 => {
            build_stream::<f32>(&device, &config, output_sample_rate, sender, f32_to_i16)?
        }
        SampleFormat::I16 => {
            build_stream::<i16>(&device, &config, output_sample_rate, sender, |sample| {
                sample
            })?
        }
        SampleFormat::U16 => {
            build_stream::<u16>(&device, &config, output_sample_rate, sender, u16_to_i16)?
        }
        other => return Err(format!("unsupported sample format: {other:?}").into()),
    };

    stream.play()?;

    let stdout = io::stdout();
    let mut stdout = stdout.lock();
    loop {
        match receiver.recv_timeout(Duration::from_secs(5)) {
            Ok(bytes) => stdout.write_all(&bytes)?,
            Err(mpsc::RecvTimeoutError::Timeout) => {
                eprintln!("[openpod-capture] no loopback audio received yet");
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => {
                return Err("capture stream disconnected".into());
            }
        }
    }
}

fn requested_sample_rate() -> Result<Option<u32>, Box<dyn Error>> {
    let Some(value) = std::env::args().nth(1) else {
        return Ok(None);
    };
    if value == "native" || value.starts_with("--") {
        return Ok(None);
    }
    Ok(Some(value.parse::<u32>()?))
}

fn requested_buffer_frames() -> Result<Option<u32>, Box<dyn Error>> {
    let Some(value) = std::env::args().nth(2) else {
        return Ok(None);
    };
    if value == "default" || value.starts_with("--") {
        return Ok(None);
    }
    Ok(Some(value.parse::<u32>()?))
}

fn build_stream<T>(
    device: &cpal::Device,
    config: &StreamConfig,
    output_sample_rate: u32,
    sender: mpsc::SyncSender<Vec<u8>>,
    convert: fn(T) -> i16,
) -> Result<cpal::Stream, cpal::BuildStreamError>
where
    T: cpal::SizedSample + Copy + Send + 'static,
{
    let channels = usize::from(config.channels);
    let mut downsampler = Downsampler::new(config.sample_rate.0, output_sample_rate);
    device.build_input_stream(
        config,
        move |data: &[T], _| {
            let mut bytes = Vec::with_capacity((data.len() / channels.max(1)) * 4);
            for frame in data.chunks(channels.max(1)) {
                let left = frame.first().copied().map(convert).unwrap_or(0);
                let right = frame.get(1).copied().map(convert).unwrap_or(left);
                downsampler.push(left, right, &mut bytes);
            }
            let _ = sender.try_send(bytes);
        },
        move |error| eprintln!("[openpod-capture] stream error: {error}"),
        None,
    )
}

struct Downsampler {
    input_rate: u32,
    output_rate: u32,
    accumulator: u32,
}

impl Downsampler {
    fn new(input_rate: u32, output_rate: u32) -> Self {
        Self {
            input_rate,
            output_rate,
            accumulator: 0,
        }
    }

    fn push(&mut self, left: i16, right: i16, output: &mut Vec<u8>) {
        self.accumulator = self.accumulator.saturating_add(self.output_rate);
        while self.accumulator >= self.input_rate {
            self.accumulator -= self.input_rate;
            output.extend_from_slice(&left.to_le_bytes());
            output.extend_from_slice(&right.to_le_bytes());
        }
    }
}

fn f32_to_i16(sample: f32) -> i16 {
    let clamped = sample.clamp(-1.0, 1.0);
    (clamped * f32::from(i16::MAX)) as i16
}

fn u16_to_i16(sample: u16) -> i16 {
    (i32::from(sample) - 32768) as i16
}
