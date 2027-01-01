// Probe 102 (engine residual): io::Error downcast
// classification.  symplect3d error_code distinguishes
// qa_failed / verify_failed / invalid_proof via
// e.get_ref().is_some_and(|inner| inner.is::<T>()); Rattle
// std io::Error has no get_ref/downcast, but Error::new
// keeps the payload's Display+Debug text, so the converter
// recovers the check from the Debug anchor
// `Custom { kind: .., error: T(..) }`.  A plain string
// payload that merely mentions the anchor text must not
// classify, and a context rewrap (Error::new(kind, text))
// loses the classification exactly as in Rust.
use std::fmt;
use std::io::{self, ErrorKind};

#[derive(Debug)]
struct QaFailure(String);

impl fmt::Display for QaFailure {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for QaFailure {}

mod proof {
    use std::fmt;

    #[derive(Debug)]
    pub struct VerifyFailure(pub usize);

    impl fmt::Display for VerifyFailure {
        fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
            write!(f, "verification failed with {} problems", self.0)
        }
    }

    impl std::error::Error for VerifyFailure {}

    #[derive(Debug)]
    pub struct InvalidProof(pub String);

    impl fmt::Display for InvalidProof {
        fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
            write!(f, "invalid proof: {}", self.0)
        }
    }

    impl std::error::Error for InvalidProof {}
}

fn error_code(e: &io::Error) -> &'static str {
    match e.kind() {
        ErrorKind::InvalidInput => "invalid_arguments",
        _ if e.get_ref().is_some_and(|inner| inner.is::<QaFailure>()) => "qa_failed",
        _ if e
            .get_ref()
            .is_some_and(|inner| inner.is::<proof::VerifyFailure>()) =>
        {
            "verify_failed"
        }
        _ if e
            .get_ref()
            .is_some_and(|inner| inner.is::<proof::InvalidProof>()) =>
        {
            "invalid_proof"
        }
        _ => "io_error",
    }
}

fn context(e: io::Error, what: &str) -> io::Error {
    io::Error::new(e.kind(), format!("{what}: {e}"))
}

pub fn main() {
    let qa = io::Error::other(QaFailure("picture is wrong".into()));
    println!("{} {}", error_code(&qa), qa);
    let verify = io::Error::other(proof::VerifyFailure(3));
    println!("{} {}", error_code(&verify), verify);
    let invalid = io::Error::other(proof::InvalidProof("bad hash".into()));
    println!("{} {}", error_code(&invalid), invalid);
    let plain = io::Error::new(ErrorKind::NotFound, "missing");
    println!("{} {:?}", error_code(&plain), plain.kind());
    let forged = io::Error::other("x, error: QaFailure(y)".to_string());
    println!("{} {}", error_code(&forged), forged);
    let wrapped = context(io::Error::other(QaFailure("boom".into())), "render");
    println!("{} {}", error_code(&wrapped), wrapped);
    let args = io::Error::new(ErrorKind::InvalidInput, "bad flag");
    println!("{} {}", error_code(&args), args);
}
