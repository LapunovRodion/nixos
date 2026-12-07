mod config;
mod engine;
mod seal;

use config::{apply_theme, Config, THEME_NAMES};
use engine::CrimsonEyeEngine;
use fontdue::{Font, FontSettings};
use image::{codecs::png::PngEncoder, ExtendedColorType, ImageEncoder};
use std::io::{self, BufRead, Write};
use std::time::Instant;

const COLS: usize = 96;
const ROWS: usize = 32;
const CW: usize = 6;
const CH: usize = 10;
const WIDTH: usize = COLS * CW;
const HEIGHT: usize = ROWS * CH;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args().skip(1);
    let mut cfg = Config::default();
    let theme = args.next().unwrap_or_else(|| "violet".into());
    let theme = THEME_NAMES.iter().position(|name| name.eq_ignore_ascii_case(&theme)).ok_or("unknown theme")?;
    apply_theme(&mut cfg, theme);
    cfg.eye_scale = args.next().as_deref().unwrap_or("0.8").parse()?;
    if !(0.15..=3.0).contains(&cfg.eye_scale) { return Err("eye scale outside 0.15..=3.0".into()); }
    cfg.tex_size = 192.0;
    let font = Font::from_bytes(include_bytes!("../assets/NotoSansMono-Bold.ttf") as &[u8], FontSettings::default())?;
    let glyphs: Vec<_> = (0..128).map(|c| font.rasterize(c as u8 as char, 9.0)).collect();
    let mut engine = CrimsonEyeEngine::new(COLS, ROWS, CW as f32 / CH as f32, &cfg);
    engine.set_seal(seal::kanji(cfg.seal_kanji, cfg.seal_res as usize));
    let mut pixels = vec![0; WIDTH * HEIGHT * 4];
    let mut png = Vec::new();
    let mut stdout = io::stdout().lock();
    let start = Instant::now();
    for line in io::stdin().lock().lines() {
        let line = line?;
        let (x, y) = line.split_once(' ').ok_or("missing mouse coordinates")?;
        let t = start.elapsed().as_secs_f32();
        let blink = (1.0 - (t % 4.7 - 4.4).abs() * 9.0).max(0.0).powi(2);
        let gaze = engine.step_physics(1.0 / 15.0, x.parse()?, y.parse()?, t, 0.0, blink, &cfg);
        let frame = engine.render_frame(t, &gaze, 0.0, &cfg);
        pixels.fill(0);
        for (i, (&symbol, color)) in frame.chars.iter().zip(&frame.colors).enumerate() {
            if symbol == b' ' || !symbol.is_ascii() { continue; }
            let (metrics, alpha) = &glyphs[symbol as usize];
            let left = (i % COLS) * CW;
            let top = (i / COLS) * CH;
            for y in 0..metrics.height.min(CH) {
                for x in 0..metrics.width.min(CW) {
                    let j = ((top + y) * WIDTH + left + x) * 4;
                    pixels[j..j + 3].copy_from_slice(color);
                    pixels[j + 3] = alpha[y * metrics.width + x];
                }
            }
        }
        png.clear();
        PngEncoder::new(&mut png).write_image(&pixels, WIDTH as u32, HEIGHT as u32, ExtendedColorType::Rgba8)?;
        stdout.write_all(&(png.len() as u32).to_be_bytes())?;
        stdout.write_all(&png)?;
        stdout.flush()?;
    }
    Ok(())
}
