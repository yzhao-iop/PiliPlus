//! Request cancellation and streaming upload channels.
//!
//! Both registries are keyed by request id and live only while a request is
//! in flight, so a `cancelFuture` or upload call issued from Dart can never
//! hit an unrelated request that reused an id.

use std::collections::{HashMap, HashSet, VecDeque};
use std::future::Future;
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};

use tokio::sync::{mpsc, watch};

use crate::error::NetError;

/// Chunks that may be queued before `upload_chunk` applies backpressure.
const UPLOAD_QUEUE_CAPACITY: usize = 8;
/// Upper bound on cancellation notices received before their request starts.
const MAX_PENDING_CANCELS: usize = 1024;

static NEXT_REQUEST_ID: AtomicU32 = AtomicU32::new(1);

/// Allocates a fresh request id. `0` is never returned.
pub fn next_request_id() -> u32 {
    let id = NEXT_REQUEST_ID.fetch_add(1, Ordering::Relaxed);
    if id == 0 {
        // Skip 0 after the counter wraps.
        NEXT_REQUEST_ID.fetch_add(1, Ordering::Relaxed)
    } else {
        id
    }
}

struct CancelRegistry {
    active: HashMap<u32, watch::Sender<bool>>,
    pending: HashSet<u32>,
    pending_order: VecDeque<u32>,
}

fn cancel_registry() -> &'static Mutex<CancelRegistry> {
    static REGISTRY: OnceLock<Mutex<CancelRegistry>> = OnceLock::new();
    REGISTRY.get_or_init(|| {
        Mutex::new(CancelRegistry {
            active: HashMap::new(),
            pending: HashSet::new(),
            pending_order: VecDeque::new(),
        })
    })
}

fn lock_cancel() -> MutexGuard<'static, CancelRegistry> {
    cancel_registry()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
}

/// Cancels `request_id`. Unknown ids are remembered briefly so a cancel racing
/// ahead of request registration still takes effect.
pub fn cancel(request_id: u32) {
    let mut registry = lock_cancel();
    if let Some(sender) = registry.active.get(&request_id) {
        sender.send_replace(true);
        return;
    }
    if registry.pending.len() >= MAX_PENDING_CANCELS {
        if let Some(oldest) = registry.pending_order.pop_front() {
            registry.pending.remove(&oldest);
        }
    }
    if registry.pending.insert(request_id) {
        registry.pending_order.push_back(request_id);
    }
}

/// Cancellation channel of one in-flight request; unregisters on drop.
pub struct CancelGuard {
    request_id: u32,
    receiver: watch::Receiver<bool>,
    active: bool,
}

/// Registers a request id, rejecting ids that are already in flight.
pub fn register(request_id: Option<u32>) -> Result<Option<CancelGuard>, NetError> {
    let Some(request_id) = request_id else {
        return Ok(None);
    };
    let mut registry = lock_cancel();
    if registry.active.contains_key(&request_id) {
        return Err(NetError::invalid_request(format!(
            "request id {request_id} is already in flight"
        )));
    }
    let (sender, receiver) = watch::channel(false);
    if registry.pending.remove(&request_id) {
        sender.send_replace(true);
        return Ok(Some(CancelGuard {
            request_id,
            receiver,
            active: false,
        }));
    }
    registry.active.insert(request_id, sender);
    Ok(Some(CancelGuard {
        request_id,
        receiver,
        active: true,
    }))
}

impl CancelGuard {
    async fn wait(&mut self) {
        if *self.receiver.borrow() {
            return;
        }
        while self.receiver.changed().await.is_ok() {
            if *self.receiver.borrow() {
                return;
            }
        }
        // The sender only disappears when this guard is dropped; never resolve.
        std::future::pending::<()>().await;
    }
}

impl Drop for CancelGuard {
    fn drop(&mut self) {
        if self.active {
            lock_cancel().active.remove(&self.request_id);
        }
    }
}

/// Runs `future`, aborting it with a `cancel` error when the request is
/// cancelled through [`cancel`].
pub async fn run<T, F>(cancel: Option<CancelGuard>, future: F) -> Result<T, NetError>
where
    F: Future<Output = Result<T, NetError>>,
{
    let Some(mut guard) = cancel else {
        return future.await;
    };
    let mut future = Box::pin(future);
    tokio::select! {
        biased;
        _ = guard.wait() => Err(NetError::new("cancel", "request was cancelled")),
        result = &mut future => result,
    }
}

/// One item passed from Dart to a streaming request body.
pub enum UploadItem {
    Data(Vec<u8>),
    Fail(String),
}

struct UploadChannel {
    sender: Option<mpsc::Sender<UploadItem>>,
    receiver: Option<mpsc::Receiver<UploadItem>>,
}

fn upload_channels() -> &'static Mutex<HashMap<u32, UploadChannel>> {
    static CHANNELS: OnceLock<Mutex<HashMap<u32, UploadChannel>>> = OnceLock::new();
    CHANNELS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn lock_uploads() -> MutexGuard<'static, HashMap<u32, UploadChannel>> {
    upload_channels()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
}

/// Opens an upload channel; chunks may be queued before the HTTP request runs.
pub fn upload_begin(request_id: u32) -> Result<(), NetError> {
    let mut channels = lock_uploads();
    if channels.contains_key(&request_id) {
        return Err(NetError::invalid_request(format!(
            "upload channel for request id {request_id} is already open"
        )));
    }
    let (sender, receiver) = mpsc::channel(UPLOAD_QUEUE_CAPACITY);
    channels.insert(
        request_id,
        UploadChannel {
            sender: Some(sender),
            receiver: Some(receiver),
        },
    );
    Ok(())
}

/// Takes ownership of the receiver; the HTTP request calls this once.
pub fn take_upload_receiver(request_id: u32) -> Option<mpsc::Receiver<UploadItem>> {
    let mut channels = lock_uploads();
    let channel = channels.get_mut(&request_id)?;
    let receiver = channel.receiver.take()?;
    if channel.sender.is_none() {
        channels.remove(&request_id);
    }
    Some(receiver)
}

/// Queues one body chunk; waits while the queue is full.
pub async fn upload_chunk(request_id: u32, data: Vec<u8>) -> Result<(), NetError> {
    let sender = {
        let channels = lock_uploads();
        channels
            .get(&request_id)
            .and_then(|channel| channel.sender.clone())
            .ok_or_else(|| {
                NetError::invalid_request(format!(
                    "upload channel for request id {request_id} is not open"
                ))
            })?
    };
    sender
        .send(UploadItem::Data(data))
        .await
        .map_err(|_| NetError::new("request", "upload body is no longer being sent"))
}

/// Marks the body complete; queued chunks are still delivered. Idempotent.
pub fn upload_end(request_id: u32) {
    let mut channels = lock_uploads();
    if let Some(channel) = channels.get_mut(&request_id) {
        channel.sender = None;
        if channel.receiver.is_none() {
            channels.remove(&request_id);
        }
    }
}

/// Fails the body with a Dart-side message so the request aborts.
pub async fn upload_fail(request_id: u32, message: String) -> Result<(), NetError> {
    let sender = {
        let mut channels = lock_uploads();
        let Some(channel) = channels.get_mut(&request_id) else {
            return Ok(());
        };
        channel.sender.take()
    };
    let Some(sender) = sender else {
        return Ok(());
    };
    sender
        .send(UploadItem::Fail(message))
        .await
        .map_err(|_| NetError::new("request", "upload body is no longer being sent"))
}

/// Drops the channel once the upload request has finished or been aborted.
pub fn cleanup_upload(request_id: u32) {
    lock_uploads().remove(&request_id);
}
