// The desktop benchmark with Tauri: see ../../../page/bench.js for what each answer has to be.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::{Deserialize, Serialize};
use std::{sync::LazyLock, time::Instant};
use tauri::{
    http,
    ipc::{InvokeBody, Request, Response},
};

#[derive(Deserialize)]
struct Item {
    #[allow(dead_code)]
    id: u64,
    #[allow(dead_code)]
    name: String,
    price: f64,
}

#[derive(Deserialize)]
struct Order {
    items: Vec<Item>,
}

#[derive(Serialize)]
struct Total {
    count: usize,
    sum: f64,
}

const MOST: usize = 10_001_000;

// Made when the page asks for the first time.
static DATA: LazyLock<Vec<u8>> = LazyLock::new(|| (0..MOST).map(|i| ((i * 7 + i / 256) % 251) as u8).collect());
static START: LazyLock<Instant> = LazyLock::new(Instant::now);

fn describe(body: &[u8]) -> String {
    format!("{} {}", body.len(), body.last().map(|b| b.to_string()).unwrap_or_default())
}

fn sum(order: &Order) -> Total {
    Total { count: order.items.len(), sum: order.items.iter().map(|item| item.price).sum() }
}

#[tauri::command]
fn plan() -> String {
    std::env::var("BENCH_PLAN").unwrap_or_default()
}

#[tauri::command]
fn now(i: String) -> String {
    format!("{i} {}", START.elapsed().as_nanos())
}

#[tauri::command]
fn data(size: usize) -> Result<Response, String> {
    let bytes = DATA.get(..size).ok_or("there is less")?;
    Ok(Response::new(bytes.to_vec()))
}

#[tauri::command]
fn upload(request: Request) -> Result<String, String> {
    match request.body() {
        InvokeBody::Raw(body) => Ok(describe(body)),
        InvokeBody::Json(_) => Err("bytes are expected".into()),
    }
}

#[tauri::command]
fn total(order: Order) -> Total {
    sum(&order)
}

#[tauri::command]
fn ready(at: String) {
    println!("ready {at}");
}

#[tauri::command]
fn done(app: tauri::AppHandle, results: String) {
    println!("done {results}");
    app.exit(0);
}

// The same for fetch(), at bench://localhost.
fn answer(request: http::Request<Vec<u8>>) -> http::Response<Vec<u8>> {
    let query = |name: &str| {
        let all = request.uri().query().unwrap_or_default();
        all.split('&').filter_map(|pair| pair.split_once('=')).find(|(key, _)| *key == name).map(|(_, value)| value)
    };
    let respond = |status: u16, kind: &str, body: Vec<u8>| {
        http::Response::builder()
            .status(status)
            .header(http::header::CONTENT_TYPE, kind)
            .header(http::header::CACHE_CONTROL, "no-store")
            .header(http::header::ACCESS_CONTROL_ALLOW_ORIGIN, "*") // the page is at tauri://localhost
            .body(body)
            .unwrap()
    };
    match request.uri().path() {
        "/api/now" => respond(200, "text/plain", now(query("i").unwrap_or_default().into()).into_bytes()),
        "/api/data" => match query("size").and_then(|size| DATA.get(..size.parse().ok()?)) {
            Some(bytes) => respond(200, "application/octet-stream", bytes.to_vec()),
            None => respond(400, "text/plain", b"there is less".to_vec()),
        },
        "/api/upload" => respond(200, "text/plain", describe(request.body()).into_bytes()),
        "/api/total" => match serde_json::from_slice::<Order>(request.body()) {
            Ok(order) => respond(200, "application/json", serde_json::to_vec(&sum(&order)).unwrap()),
            Err(error) => respond(400, "text/plain", error.to_string().into_bytes()),
        },
        _ => respond(404, "text/plain", Vec::new()),
    }
}

fn main() {
    LazyLock::force(&START);
    tauri::Builder::default()
        .register_uri_scheme_protocol("bench", |_, request| answer(request))
        .invoke_handler(tauri::generate_handler![plan, now, data, upload, total, ready, done])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
