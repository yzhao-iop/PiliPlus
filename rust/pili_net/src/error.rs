use std::fmt;

/// Transport error that crosses the bridge as a Dart exception.
///
/// `kind` deliberately uses the vocabulary the Dart adapter exposes, so
/// mapping it onto `DioExceptionType` never requires parsing `message`:
/// `timeout`, `connectionTimeout`, `connectionError`, `receiveTimeout`,
/// `sendTimeout`, `cancel`, `redirect`, `decode`, `request`,
/// `invalidRequest`, `dns`, `client` and `unknown`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NetError {
    pub kind: String,
    pub message: String,
}

impl NetError {
    pub fn new(kind: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            kind: kind.into(),
            message: message.into(),
        }
    }

    pub fn invalid_request(message: impl Into<String>) -> Self {
        Self::new("invalidRequest", message)
    }

    pub fn dns(message: impl Into<String>) -> Self {
        Self::new("dns", message)
    }

    /// Flattens a `reqwest::Error` and its source chain into one message.
    ///
    /// `reqwest::Error` is not `Clone` and does not expose its source chain
    /// through `Display`, so this is the only place the details are captured.
    pub fn from_reqwest(error: &reqwest::Error) -> Self {
        let kind = if error.is_timeout() {
            if error.is_connect() {
                "connectionTimeout"
            } else {
                "timeout"
            }
        } else if error.is_connect() {
            "connectionError"
        } else if error.is_redirect() {
            "redirect"
        } else if error.is_body() || error.is_decode() {
            "decode"
        } else if error.is_request() {
            "request"
        } else {
            "unknown"
        };

        let mut message = error.to_string();
        let mut source = std::error::Error::source(error);
        while let Some(cause) = source {
            message.push_str(": ");
            message.push_str(&cause.to_string());
            source = cause.source();
        }
        Self::new(kind, message)
    }
}

impl fmt::Display for NetError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}: {}", self.kind, self.message)
    }
}

impl std::error::Error for NetError {}
