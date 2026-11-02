//! Pin environment-selected trust-store behavior before upgrading its loader.
//!
//! Each observation runs in a subprocess so SSL_CERT_FILE/SSL_CERT_DIR cannot
//! race other tests or fall through to the machine's real trust store.

use std::fs;
use std::path::PathBuf;
use std::process::Command;

#[test]
fn native_store_probe() {
    let Some(expected_path) = std::env::var_os("HXRT_TEST_NATIVE_STORE_EXPECTED") else {
        return;
    };
    let expected = fs::read(expected_path).unwrap();
    let certs = hxrt::ssl::cert_load_defaults();
    let certs = certs.borrow();
    if expected.is_empty() {
        assert!(certs.chain_der().is_empty());
    } else {
        assert_eq!(certs.chain_der(), &[expected]);
    }
}

struct Fixture(PathBuf);

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn native_store_selection_and_partial_failure_contract() {
    let fixture = Fixture(
        std::env::temp_dir().join(format!("hxrt-native-store-contract-{}", std::process::id())),
    );
    // Refuse to reuse a stale directory: observations must use only our inputs.
    fs::create_dir(&fixture.0).unwrap();
    let rcgen::CertifiedKey { cert, .. } =
        rcgen::generate_simple_self_signed(vec!["localhost".to_string()]).unwrap();
    let valid = fixture.0.join("valid.pem");
    let malformed = fixture.0.join("malformed.pem");
    let expected_one = fixture.0.join("expected.der");
    let expected_empty = fixture.0.join("empty.der");
    fs::write(&valid, cert.pem()).unwrap();
    fs::write(
        &malformed,
        format!(
            "{}-----BEGIN CERTIFICATE-----\n!!!!\n-----END CERTIFICATE-----\n",
            cert.pem()
        ),
    )
    .unwrap();
    fs::write(&expected_one, cert.der().as_ref()).unwrap();
    fs::write(&expected_empty, []).unwrap();
    for dir in ["hashed", "unrelated", "empty"] {
        fs::create_dir(fixture.0.join(dir)).unwrap();
    }
    fs::write(fixture.0.join("hashed/01234567.0"), cert.pem()).unwrap();
    fs::write(fixture.0.join("unrelated/notes.pem"), cert.pem()).unwrap();

    for (name, file, directory, expect_one) in [
        (
            "valid file survives missing directory",
            "valid.pem",
            "missing",
            true,
        ),
        (
            "hashed directory survives missing file",
            "missing.pem",
            "hashed",
            true,
        ),
        (
            "unrelated directory files are not trust roots",
            "missing.pem",
            "unrelated",
            false,
        ),
        (
            "malformed file is discarded as a whole",
            "malformed.pem",
            "empty",
            false,
        ),
        ("duplicate roots are removed", "valid.pem", "hashed", true),
        (
            "missing stores return an empty chain",
            "missing.pem",
            "missing",
            false,
        ),
    ] {
        let result = Command::new(std::env::current_exe().unwrap())
            .args(["--exact", "native_store_probe", "--nocapture"])
            .env("SSL_CERT_FILE", fixture.0.join(file))
            .env("SSL_CERT_DIR", fixture.0.join(directory))
            .env(
                "HXRT_TEST_NATIVE_STORE_EXPECTED",
                if expect_one {
                    &expected_one
                } else {
                    &expected_empty
                },
            )
            .output()
            .unwrap();
        assert!(
            result.status.success(),
            "{name}: {}{}",
            String::from_utf8_lossy(&result.stdout),
            String::from_utf8_lossy(&result.stderr)
        );
    }
}
