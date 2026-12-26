//! read-photo MODELS_DIR THREADS WIDTH HEIGHT PICTURE.bgr > MUSICXML
use std::{fs, time::Instant};
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let models: Vec<Vec<u8>> = ["segnet", "staff_pieces", "staff_relations", "encoder", "decoder"].iter().map(|n| fs::read(format!("{}/{n}.onnx", a[1])).unwrap()).collect();
    let start = Instant::now();
    let reader = photo::Reader::new([&models[0], &models[1], &models[2], &models[3], &models[4]], a[2].parse().unwrap()).unwrap();
    eprintln!("models {:.2?}", start.elapsed());
    let picture = homr_rs::preprocess::Bgr { w: a[3].parse().unwrap(), h: a[4].parse().unwrap(), data: fs::read(&a[5]).unwrap() };
    let xml = reader.read(&picture, &|share| { eprintln!("{share:.2} {:.2?}", start.elapsed()); true }).unwrap();
    println!("{xml}");
}
