//! Persistent PostgreSQL background worker holding warm Format v2 metadata
//! (`part.meta`, `primary.idx`, `.mrk`, `.mm`, `.dict`) across fresh `psql` connections.
//!
//! Strictly untuned-compliant: caches ONLY immutable file metadata/indexes (never query
//! results or filter bitmasks). Gracefully falls back to in-process execution when
//! `pg_lamina` is not in `shared_preload_libraries`.

use std::{
    collections::HashMap,
    fs,
    io::{Read, Write},
    os::unix::{
        fs::PermissionsExt,
        net::{UnixListener, UnixStream},
    },
    path::PathBuf,
    sync::{Arc, Mutex},
    time::Duration,
};

use pgrx::{bgworkers::*, pg_sys, prelude::*};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::{exec_v2, format_v2::reader::PartReader, native_store, provider_v2::V2TableDesc};

const MAX_CACHED_PARTS: usize = 256;

#[derive(Serialize, Deserialize)]
struct WorkerRequest {
    sql: String,
    table_name: String,
    part_dirs: Vec<String>,
    workers: usize,
}

#[derive(Serialize, Deserialize)]
enum WorkerResponse {
    Ok(Vec<Value>),
    Fallback,
    Err(String),
}

fn socket_path() -> Result<PathBuf, String> {
    Ok(native_store::pg_data_dir()?
        .join("pg_lamina")
        .join("engine.sock"))
}

pub(crate) fn register_bgworker_if_preloaded() {
    if unsafe { pg_sys::process_shared_preload_libraries_in_progress } {
        BackgroundWorkerBuilder::new("pg_lamina native engine")
            .set_function("pg_lamina_bgworker_main")
            .set_library("pg_lamina")
            .set_restart_time(Some(Duration::from_secs(1)))
            .load();

        BackgroundWorkerBuilder::new("pg_lamina reconciler")
            .set_type("pg_lamina reconciler launcher")
            .set_function("pg_lamina_reconcile_launcher_main")
            .set_library("pg_lamina")
            .enable_shmem_access(None)
            .set_start_time(BgWorkerStartTime::RecoveryFinished)
            .set_restart_time(Some(Duration::from_secs(2)))
            .load();
    }
}

pub(crate) fn is_available() -> bool {
    socket_path().map(|p| p.exists()).unwrap_or(false)
}

/// Dispatch directly to the persistent background worker using resolved part directory paths,
/// avoiding `PartReader::open()` in the backend process. Returns `Ok(None)` if the worker
/// is unavailable or declines the query (caller should fall back).
pub(crate) fn try_dispatch_native_paths(
    sql: &str,
    table_name: &str,
    part_dirs: Vec<String>,
    workers: usize,
) -> Result<Option<Vec<Value>>, String> {
    if part_dirs.is_empty() {
        return Ok(None);
    }
    let Ok(sock) = socket_path() else {
        return Ok(None);
    };
    let Ok(mut stream) = UnixStream::connect(&sock) else {
        return Ok(None);
    };
    let req = WorkerRequest {
        sql: sql.to_string(),
        table_name: table_name.to_string(),
        part_dirs,
        workers,
    };
    let Ok(payload) = serde_json::to_vec(&req) else {
        return Ok(None);
    };
    let len_bytes = (payload.len() as u32).to_le_bytes();
    if stream.write_all(&len_bytes).is_err() || stream.write_all(&payload).is_err() {
        return Ok(None);
    }
    let mut resp_len_buf = [0u8; 4];
    if stream.read_exact(&mut resp_len_buf).is_err() {
        return Ok(None);
    }
    let resp_len = u32::from_le_bytes(resp_len_buf) as usize;
    let mut resp_buf = vec![0u8; resp_len];
    if stream.read_exact(&mut resp_buf).is_err() {
        return Ok(None);
    }
    let Ok(resp) = serde_json::from_slice::<WorkerResponse>(&resp_buf) else {
        return Ok(None);
    };
    match resp {
        WorkerResponse::Ok(rows) => Ok(Some(rows)),
        WorkerResponse::Fallback => Ok(None),
        WorkerResponse::Err(e) => Err(e),
    }
}

/// Try executing `sql` against a single v2 table via the persistent background worker.
/// Falls back cleanly to in-process `exec_v2::try_execute_native` if the worker socket
/// is unavailable (e.g., `shared_preload_libraries` not configured).
pub(crate) fn try_dispatch_native(
    sql: &str,
    desc: &V2TableDesc,
    workers: usize,
) -> Result<Option<Vec<Value>>, String> {
    if desc.parts.is_empty() {
        return exec_v2::try_execute_native(sql, desc, workers);
    }

    let part_dirs: Vec<String> = desc
        .parts
        .iter()
        .map(|p| p.dir().to_string_lossy().into_owned())
        .collect();
    if let Some(rows) = try_dispatch_native_paths(sql, &desc.name, part_dirs, workers)? {
        return Ok(Some(rows));
    }

    // Fallback: execute natively in-process (only if worker was unreachable; if worker
    // returned Fallback, in-process exec_v2 will also return None quickly).
    exec_v2::try_execute_native(sql, desc, workers)
}

fn get_or_open_part(
    cache: &Mutex<HashMap<PathBuf, Arc<PartReader>>>,
    path: PathBuf,
) -> Result<Arc<PartReader>, String> {
    {
        let g = cache.lock().unwrap();
        if let Some(p) = g.get(&path) {
            return Ok(p.clone());
        }
    }
    let opened = Arc::new(PartReader::open(&path)?);
    let mut g = cache.lock().unwrap();
    if g.len() >= MAX_CACHED_PARTS {
        g.clear();
    }
    g.insert(path, opened.clone());
    Ok(opened)
}

fn handle_client(
    mut stream: UnixStream,
    part_cache: Arc<Mutex<HashMap<PathBuf, Arc<PartReader>>>>,
) {
    let mut len_buf = [0u8; 4];
    if stream.read_exact(&mut len_buf).is_err() {
        return;
    }
    let len = u32::from_le_bytes(len_buf) as usize;
    if len > 16 * 1024 * 1024 {
        return;
    }
    let mut buf = vec![0u8; len];
    if stream.read_exact(&mut buf).is_err() {
        return;
    }
    let resp = match serde_json::from_slice::<WorkerRequest>(&buf) {
        Err(e) => WorkerResponse::Err(format!("decode worker request: {e}")),
        Ok(req) => {
            let parts_res: Result<Vec<Arc<PartReader>>, String> = req
                .part_dirs
                .into_iter()
                .map(|p| get_or_open_part(&part_cache, PathBuf::from(p)))
                .collect();
            match parts_res {
                Err(e) => WorkerResponse::Err(e),
                Ok(parts) => {
                    if let Some(first) = parts.first() {
                        let desc = V2TableDesc {
                            table_id: 0,
                            name: req.table_name,
                            schema: first.meta().arrow_schema(),
                            sort_keys: first.meta().sort_keys.clone(),
                            row_count: parts.iter().map(|p| p.meta().row_count).sum(),
                            parts,
                        };
                        match exec_v2::try_execute_native(&req.sql, &desc, req.workers) {
                            Ok(Some(rows)) => WorkerResponse::Ok(rows),
                            Ok(None) => WorkerResponse::Fallback,
                            Err(e) => WorkerResponse::Err(e),
                        }
                    } else {
                        WorkerResponse::Fallback
                    }
                }
            }
        }
    };

    if let Ok(encoded) = serde_json::to_vec(&resp) {
        let _ = stream.write_all(&(encoded.len() as u32).to_le_bytes());
        let _ = stream.write_all(&encoded);
    }
}

#[pg_guard]
#[no_mangle]
pub extern "C-unwind" fn pg_lamina_bgworker_main(_arg: pg_sys::Datum) {
    BackgroundWorker::attach_signal_handlers(SignalWakeFlags::SIGTERM | SignalWakeFlags::SIGHUP);
    exec_v2::pool::warm_up();

    let sock_path = match socket_path() {
        Ok(p) => p,
        Err(e) => {
            pgrx::warning!("pg_lamina bgworker failed to resolve socket path: {e}");
            return;
        }
    };
    if let Some(parent) = sock_path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let _ = fs::remove_file(&sock_path);

    let listener = match UnixListener::bind(&sock_path) {
        Ok(l) => l,
        Err(e) => {
            pgrx::warning!(
                "pg_lamina bgworker bind {} failed: {e}",
                sock_path.display()
            );
            return;
        }
    };
    let _ = fs::set_permissions(&sock_path, fs::Permissions::from_mode(0o600));
    let _ = listener.set_nonblocking(true);

    let part_cache: Arc<Mutex<HashMap<PathBuf, Arc<PartReader>>>> =
        Arc::new(Mutex::new(HashMap::new()));

    while !BackgroundWorker::sigterm_received() {
        match listener.accept() {
            Ok((stream, _)) => {
                let _ = stream.set_nonblocking(false);
                let cache_clone = part_cache.clone();
                std::thread::spawn(move || handle_client(stream, cache_clone));
            }
            Err(ref e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                std::thread::sleep(Duration::from_micros(200));
            }
            Err(_) => {
                std::thread::sleep(Duration::from_millis(10));
            }
        }
    }

    let _ = fs::remove_file(&sock_path);
}

/// Persistent reconciler launcher: polls `$PGDATA/pg_lamina/_dirty/` every
/// `lamina.reconcile_interval_ms` and spawns a short-lived dynamic SPI worker
/// for each database with pending heap changes.
#[pg_guard]
#[no_mangle]
pub extern "C-unwind" fn pg_lamina_reconcile_launcher_main(_arg: pg_sys::Datum) {
    BackgroundWorker::attach_signal_handlers(SignalWakeFlags::SIGTERM | SignalWakeFlags::SIGHUP);

    loop {
        let interval_ms = crate::reconcile_interval_ms();
        let sleep_ms = if interval_ms <= 0 {
            1000u64
        } else {
            interval_ms as u64
        };
        if !BackgroundWorker::wait_latch(Some(Duration::from_millis(sleep_ms))) {
            break;
        }
        if interval_ms <= 0 {
            continue;
        }

        let Ok(dirty_dir) = native_store::dirty_dir() else {
            continue;
        };
        let Ok(entries) = fs::read_dir(&dirty_dir) else {
            continue;
        };

        let mut dirty_dbs: Vec<(u32, PathBuf)> = Vec::new();
        for entry in entries.flatten() {
            let path = entry.path();
            if let Some(name) = path.file_name().and_then(|s| s.to_str()) {
                if let Ok(db_oid) = name.parse::<u32>() {
                    dirty_dbs.push((db_oid, path));
                }
            }
        }
        dirty_dbs.sort_by_key(|(oid, _)| *oid);

        for (db_oid, marker_path) in dirty_dbs {
            if BackgroundWorker::sigterm_received() {
                break;
            }
            // Remove marker BEFORE spawning worker: any commit occurring while the worker
            // runs will recreate the marker so no update is ever missed.
            let _ = fs::remove_file(&marker_path);

            let worker_name = format!("pg_lamina reconcile db {db_oid}");
            let handle = BackgroundWorkerBuilder::new(&worker_name)
                .set_type("pg_lamina reconciler worker")
                .set_library("pg_lamina")
                .set_function("pg_lamina_reconcile_db_main")
                .enable_spi_access()
                .set_restart_time(None)
                .set_argument(Some(pg_sys::Datum::from(db_oid as usize)))
                .load_dynamic();

            if handle.is_err() {
                // Worker slots temporarily exhausted; re-mark dirty to retry next tick.
                let _ = native_store::mark_db_dirty_now(db_oid);
            }
        }
    }
}

/// Short-lived dynamic SPI worker that reconciles all dirty `lamina` tables in a single database.
#[pg_guard]
#[no_mangle]
pub extern "C-unwind" fn pg_lamina_reconcile_db_main(arg: pg_sys::Datum) {
    BackgroundWorker::attach_signal_handlers(SignalWakeFlags::SIGTERM);

    let db_oid_u32 = arg.value() as u32;
    if db_oid_u32 == 0 {
        return;
    }
    let db_oid = pg_sys::Oid::from(db_oid_u32);
    BackgroundWorker::connect_worker_to_spi_by_oid(Some(db_oid), None);

    let dirty_ids: Vec<i64> = BackgroundWorker::transaction(|| {
        let has_sync =
            Spi::get_one::<bool>("SELECT pg_catalog.to_regclass('lamina.sync_state') IS NOT NULL")
                .ok()
                .flatten()
                .unwrap_or(false);
        if !has_sync {
            return Vec::new();
        }
        crate::reconcile::list_dirty_table_ids().unwrap_or_default()
    });

    let mut needs_retry = false;
    for table_id in dirty_ids {
        if BackgroundWorker::sigterm_received() {
            needs_retry = true;
            break;
        }
        let outcome = BackgroundWorker::transaction(|| {
            crate::reconcile::reconcile_table_by_id(table_id, false, true)
                .map_err(|e| e.to_string())
        });
        match outcome {
            Ok(crate::reconcile::ReconcileOutcome::SkippedLocked) => {
                needs_retry = true;
            }
            Ok(_) => {}
            Err(err_msg) => {
                pgrx::warning!(
                    "pg_lamina auto-reconcile failed for table_id {table_id} in db {db_oid_u32}: {err_msg}"
                );
                BackgroundWorker::transaction(|| {
                    crate::reconcile::record_reconcile_error(table_id, &err_msg);
                });
            }
        }
    }

    if needs_retry {
        let _ = native_store::mark_db_dirty_now(db_oid_u32);
    }
}
