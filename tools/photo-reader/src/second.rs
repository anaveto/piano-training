//! A second look at every staff: read again from a closer crop, and from the averaged probabilities of both, as homr tried it
//! (https://github.com/liebharc/homr/pull/233). The reading with most bars that fill wins; where the two crops differ, the notes are marked.
use homr_rs::{
    braces::unit_size,
    decoder::{Decoder, Step},
    staff::Staff,
    staff_image::Regions,
    tokens::{is_lower, sort_token_chords, Symbol},
};

/// The staff's part of the page reaches only `margin` staff spaces above and below it: neighbours that are not there keep it from going farther.
pub fn closer(regions: &Regions, staff: &Staff, margin: f64) -> Regions {
    let mut extents = regions.extents.clone();
    let reach = margin * unit_size(staff);
    extents.push((staff.min_x, staff.max_x, staff.min_y - reach - 1e6, staff.min_y - reach));
    extents.push((staff.min_x, staff.max_x, staff.max_y + reach, staff.max_y + reach + 1e6));
    Regions { extents }
}

fn log_shares(logits: &[f32]) -> Vec<f32> {
    let most = logits.iter().cloned().fold(f32::MIN, f32::max);
    let sum = logits.iter().map(|v| (v - most).exp()).sum::<f32>().ln();
    logits.iter().map(|v| v - most - sum).collect()
}

/// One reading of all pictures of a staff at once.
pub fn together(decoder: &Decoder, contexts: &[Vec<f32>]) -> Result<Vec<Step>, String> {
    let mut sessions = contexts.iter().map(|c| decoder.session(c)).collect::<Result<Vec<_>, _>>()?;
    let (mut tokens, mut out): ([usize; 5], Vec<Step>) = ([1, 0, 0, 0, 0], vec![]);
    while out.len() < 608 {
        let steps = sessions.iter_mut().map(|s| s.step(tokens)).collect::<Result<Vec<_>, _>>()?;
        let logits: [Vec<f32>; 6] = std::array::from_fn(|i| {
            let mut sum = vec![0.0; steps[0].logits[i].len()];
            for step in &steps {
                log_shares(&step.logits[i]).iter().zip(&mut sum).for_each(|(a, b)| *b += a / steps.len() as f32);
            }
            sum
        });
        let t: [usize; 6] = std::array::from_fn(|i| (0..logits[i].len()).max_by(|&a, &b| logits[i][a].total_cmp(&logits[i][b])).unwrap());
        out.push(Step { tokens: t, attention: steps[0].attention, logits });
        if t[0] == 2 {
            break;
        }
        tokens = [t[0], t[1], t[2], t[4], t[5]];
    }
    Ok(out)
}

/// How long one staff of a bar is, played as homr's writer plays it: a chord begins when the first note that still sounds ends.
fn length(bar: &[Symbol], lower: bool) -> f64 {
    let (mut now, mut end, mut sounding): (f64, f64, Vec<f64>) = (0.0, 0.0, vec![]);
    for chord in sort_token_chords(bar) {
        let ends: Vec<f64> = chord
            .iter()
            .filter(|s| (s.rhythm.starts_with("note") || s.rhythm.starts_with("rest")) && is_lower(&s.position) == lower)
            .map(|s| s.duration().fraction)
            .map(|f| now + f.n as f64 / f.d as f64)
            .filter(|&e| e > now)
            .collect();
        if ends.is_empty() {
            continue;
        }
        sounding.extend(&ends);
        end = ends.iter().cloned().fold(end, f64::max);
        now = sounding.iter().cloned().filter(|&e| e > now + 1e-6).fold(f64::MAX, f64::min);
        sounding.retain(|&e| e > now + 1e-6);
    }
    end
}

fn bars(symbols: &[Symbol]) -> impl Iterator<Item = &[Symbol]> {
    symbols.split_inclusive(|s| s.rhythm.contains("barline") || s.rhythm.contains("repeat"))
}

/// For the upper and the lower staff of each bar, whether two readings differ in a note or its length; all where the numbers of bars do.
pub fn apart(a: &[Symbol], b: &[Symbol]) -> impl Fn(usize, bool) -> bool {
    let notes = |symbols: &[Symbol], lower: bool| -> Vec<Vec<Vec<String>>> {
        bars(symbols)
            .map(|bar| {
                let chords = sort_token_chords(bar).into_iter().map(|chord| {
                    let mut own: Vec<String> = chord.iter().filter(|s| s.rhythm.starts_with("note") && is_lower(&s.position) == lower).map(|s| format!("{} {} {}", s.rhythm, s.pitch, s.lift)).collect();
                    own.sort();
                    own
                });
                chords.filter(|c| !c.is_empty()).collect()
            })
            .collect()
    };
    let both: Vec<_> = [false, true].into_iter().map(|lower| (notes(a, lower), notes(b, lower))).collect();
    move |bar, lower| {
        let (a, b) = &both[lower as usize];
        a.len() != b.len() || a.get(bar) != b.get(bar)
    }
}

/// How many bars have the usual length on both staves.
pub fn filled(symbols: &[Symbol]) -> usize {
    let bars: Vec<(f64, f64)> = bars(symbols)
        .map(|bar| (length(bar, false), length(bar, true)))
        .filter(|l| l.0.max(l.1) > 0.0)
        .collect();
    let mut lengths: Vec<f64> = bars.iter().map(|l| l.0.max(l.1)).collect();
    lengths.sort_by(f64::total_cmp);
    let usual = lengths.get(lengths.len() / 2).cloned().unwrap_or(0.0);
    let two = bars.iter().any(|l| l.1 > 0.0);
    bars.iter().filter(|l| (l.0 - usual).abs() < 1e-3 && (!two || (l.1 - usual).abs() < 1e-3)).count()
}
