//! Reads a picture of sheet music with homr-rs, a port of homr (https://github.com/liebharc/homr), for a caller in C or Swift.
mod second;
use homr_rs::{
    decoder::{Decoder, Step},
    encoder::{self, Encoder},
    musicxml::{generate_xml_with, XmlOptions},
    page::{analyse_page, PageMasks},
    preprocess::{self, Bgr},
    relations::RelationModels,
    score::{parse_staffs_with, symbol_center, PageMapping},
    segnet::Segnet,
    staff_image::{prepare_staff, to_model_input, PreparedStaff},
    systems::repair_systems,
    tokens::{is_lower, Symbol, Vocab},
};
use std::ffi::{c_char, c_int, c_void, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;

pub struct Reader {
    segnet: Segnet,
    relations: RelationModels,
    encoder: Encoder,
    decoder: Decoder,
    vocab: Vocab,
    threads: usize,
}

impl Reader {
    /// The models as homr 1.0.0 names them: segnet, staff_pieces, staff_relations, encoder, decoder.
    pub fn new(models: [&[u8]; 5], threads: usize) -> Result<Reader, String> {
        encoder::set_threads(threads);
        Ok(Reader {
            segnet: Segnet::from_onnx(models[0])?,
            relations: RelationModels::from_onnx(models[1], models[2])?,
            encoder: Encoder::from_onnx(models[3])?,
            decoder: Decoder::from_onnx(models[4])?,
            vocab: Vocab::default(),
            threads: threads.max(1),
        })
    }

    /// The page as MusicXML. Each note has comments: where it stands in the picture, how sure its reading is, from 0 to 1, and "apart" where two readings of
    /// its bar differ.
    /// `progress` gets the share that is done, and ends the reading with `false`.
    pub fn read(&self, picture: &Bgr, progress: &(dyn Fn(f64) -> bool + Sync)) -> Result<String, String> {
        let go = |share: f64| if progress(share) { Ok(()) } else { Err("stopped".to_string()) };
        let (cropped, crop) = preprocess::autocrop(picture);
        let image = preprocess::resize_image(&cropped);
        let mut gray = preprocess::clahe(&preprocess::bgr_to_gray(&image));
        let (h, w) = (gray.h, gray.w);
        go(0.02)?;

        // The parts of the page are read side by side; homr reads one after the other, with the same result.
        let tiles = preprocess::tile_origins(h, w);
        let (next, done, read) = (AtomicUsize::new(0), AtomicUsize::new(0), Mutex::new(vec![Err("stopped".to_string()); tiles.len()]));
        std::thread::scope(|scope| {
            for _ in 0..self.threads.min(tiles.len()) {
                scope.spawn(|| loop {
                    let i = next.fetch_add(1, Ordering::Relaxed);
                    if i >= tiles.len() {
                        break;
                    }
                    let classes = self.segnet.classes(&preprocess::tile_input(&gray, tiles[i].0, tiles[i].1));
                    read.lock().unwrap()[i] = classes;
                    if !progress(0.02 + 0.38 * (done.fetch_add(1, Ordering::Relaxed) + 1) as f64 / tiles.len() as f64) {
                        next.store(tiles.len(), Ordering::Relaxed);
                    }
                });
            }
        });
        let classes = read.into_inner().unwrap().into_iter().collect::<Result<Vec<_>, _>>()?;
        let masks = preprocess::postprocess(preprocess::masks(&preprocess::merge_tiles(&classes, h, w), h, w), &mut gray);
        let staffs = analyse_page(
            &PageMasks {
                h,
                w,
                preprocessed: &gray.data,
                notehead: &masks.notehead,
                symbols: &masks.symbols,
                staff: &masks.staff,
                clefs_keys: &masks.clefs_keys,
                stem_rests: &masks.stems_rest,
            },
            &self.relations,
        )?;
        let staffs = repair_systems(staffs)?;
        go(0.45)?;

        let page = PageMapping { cropped: (cropped.h, cropped.w), preprocessed: (h, w), crop: (crop.0 as f64, crop.1 as f64) };
        let (mut done, all) = (0, staffs.iter().map(|s| s.staffs.len()).sum::<usize>());
        let voices = parse_staffs_with(staffs, &mut |_, staff, grand, regions| {
            let prepared = prepare_staff(staff, &gray, regions)?;
            let first = self.encoder.encode(&to_model_input(&prepared.canvas))?;
            let one = self.symbols(&self.decoder.generate(&first)?, grand, &page, &prepared);
            go(0.45 + 0.55 * (done as f64 + 0.4) / all as f64)?;
            let closer = prepare_staff(staff, &gray, &second::closer(regions, staff, 3.0))?;
            let contexts = [first, self.encoder.encode(&to_model_input(&closer.canvas))?];
            let two = self.symbols(&self.decoder.generate(&contexts[1])?, grand, &page, &closer);
            let both = self.symbols(&second::together(&self.decoder, &contexts)?, grand, &page, &prepared);
            let apart = second::apart(&one, &two);
            // The first of those with most bars that fill.
            let mut symbols = [both, one, two].into_iter().rev().max_by_key(|s| second::filled(s)).unwrap();
            let mut bar = 0;
            for symbol in &mut symbols {
                if apart(bar, is_lower(&symbol.position)) {
                    symbol.extra.push("apart".into());
                }
                bar += (symbol.rhythm.contains("barline") || symbol.rhythm.contains("repeat")) as usize;
            }
            done += 1;
            go(0.45 + 0.55 * done as f64 / all as f64)?;
            Ok(symbols)
        })?;
        generate_xml_with(&voices, "", XmlOptions { note_comments: Some(|symbol| symbol.extra.clone()) })
    }

    fn symbols(&self, steps: &[Step], grand: bool, page: &PageMapping, prepared: &PreparedStaff) -> Vec<Symbol> {
        let mut symbols: Vec<Symbol> = vec![];
        for step in steps {
            let Some(mut symbol) = step.symbol(&self.vocab) else { continue };
            if !grand && is_lower(&symbol.position) {
                continue;
            }
            symbol.image_coordinates = symbol_center(&symbol).map(|c| page.apply(prepared.mapping.to_page(c)));
            // The least sure of rhythm, pitch and sign.
            let sure = (0..3).map(|i| share(&step.logits[i], step.tokens[i])).fold(1.0, f32::min);
            symbol.extra = vec![format!("sure {sure:.3}")];
            symbols.push(symbol);
        }
        symbols
    }
}

/// The probability of one of the choices.
fn share(logits: &[f32], chosen: usize) -> f32 {
    let Some(&own) = logits.get(chosen) else { return 1.0 };
    1.0 / logits.iter().map(|l| (l - own).exp()).sum::<f32>()
}

#[repr(C)]
pub struct Bytes {
    data: *const u8,
    length: usize,
}

fn text(out: Result<Result<String, String>, Box<dyn std::any::Any + Send>>, failed: *mut c_int) -> *mut c_char {
    let (text, bad) = match out {
        Ok(Ok(text)) => (text, 0),
        Ok(Err(text)) => (text, 1),
        Err(_) => ("the reader stopped at a fault".to_string(), 1),
    };
    unsafe { *failed = bad };
    CString::new(text.replace('\0', "")).unwrap().into_raw()
}

/// # Safety
/// `models`: five files in memory, in the order of `Reader::new`. Null where one is not as expected.
#[no_mangle]
pub unsafe extern "C" fn photo_reader(models: *const Bytes, threads: c_int) -> *mut Reader {
    let model = |i: usize| {
        let m = &*models.add(i);
        std::slice::from_raw_parts(m.data, m.length)
    };
    match catch_unwind(AssertUnwindSafe(|| Reader::new([model(0), model(1), model(2), model(3), model(4)], threads.max(1) as usize))) {
        Ok(Ok(reader)) => Box::into_raw(Box::new(reader)),
        _ => std::ptr::null_mut(),
    }
}

/// # Safety
/// A reader of `photo_reader`, not used any more.
#[no_mangle]
pub unsafe extern "C" fn photo_reader_free(reader: *mut Reader) {
    if !reader.is_null() {
        drop(Box::from_raw(reader));
    }
}

/// The page as MusicXML, or what went wrong with `failed` 1; the caller frees the text with `photo_text_free`.
/// # Safety
/// `bgr`: 3 bytes a pixel, no gaps. `progress` is called from several threads.
#[no_mangle]
pub unsafe extern "C" fn photo_read(
    reader: *const Reader,
    bgr: *const u8,
    width: usize,
    height: usize,
    progress: extern "C" fn(*mut c_void, f64) -> bool,
    context: *mut c_void,
    failed: *mut c_int,
) -> *mut c_char {
    let picture = Bgr { w: width, h: height, data: std::slice::from_raw_parts(bgr, 3 * width * height).to_vec() };
    let context = context as usize;
    let reader = &*reader;
    text(catch_unwind(AssertUnwindSafe(|| reader.read(&picture, &move |share| progress(context as *mut c_void, share)))), failed)
}

/// # Safety
/// A text of `photo_read`.
#[no_mangle]
pub unsafe extern "C" fn photo_text_free(text: *mut c_char) {
    if !text.is_null() {
        drop(CString::from_raw(text));
    }
}
