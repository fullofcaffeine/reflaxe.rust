//! Freeze the portable PEM container contract before changing its parser.
//!
//! The tiny byte payloads deliberately test container decoding, not valid keys
//! or trust anchors. Real certificate/key use remains covered by the TLS tests.

use hxrt::ssl;
use rustls::pki_types::PrivateKeyDer;

fn pem(label: &str, payload: &str) -> String {
    format!("-----BEGIN {label}-----\n{payload}\n-----END {label}-----\n")
}

#[test]
fn certificates_keep_order_skip_other_sections_and_stop_at_malformed_input() {
    let first = pem("CERTIFICATE", "AQID");
    let second = pem("CERTIFICATE", "BAUG");
    let unrelated = pem("PRIVATE KEY", "BwgJ");
    let cert = ssl::cert_from_string(&format!("{first}{unrelated}{second}"));
    assert_eq!(cert.borrow().chain_der(), &[vec![1, 2, 3], vec![4, 5, 6]]);
    let next = ssl::cert_next(&cert).expect("second certificate");
    assert_eq!(next.borrow().chain_der(), &[vec![4, 5, 6]]);
    assert!(ssl::cert_next(&next).is_none());

    let malformed = pem("CERTIFICATE", "!!!!");
    let cert = ssl::cert_from_string(&format!("{first}{malformed}{second}"));
    assert_eq!(cert.borrow().chain_der(), &[vec![1, 2, 3]]);
    let bad_other_section = pem("PRIVATE KEY", "!!!!");
    let mixed = ssl::cert_from_string(&format!("{first}{bad_other_section}{second}"));
    assert_eq!(mixed.borrow().chain_der(), &[vec![1, 2, 3]]);
    assert!(ssl::cert_from_string(&malformed)
        .borrow()
        .chain_der()
        .is_empty());
    assert!(ssl::cert_from_string("no PEM sections")
        .borrow()
        .chain_der()
        .is_empty());
    ssl::cert_add_pem(&cert, &second);
    assert_eq!(cert.borrow().chain_der(), &[vec![1, 2, 3], vec![4, 5, 6]]);
}

#[test]
fn real_certificate_and_private_key_roundtrip() {
    let rcgen::CertifiedKey { cert, key_pair } =
        rcgen::generate_simple_self_signed(vec!["localhost".to_string()]).unwrap();
    let parsed_cert = ssl::cert_from_string(&cert.pem());
    assert_eq!(
        parsed_cert.borrow().chain_der(),
        &[cert.der().as_ref().to_vec()]
    );
    let parsed_key = ssl::key_read_pem(&key_pair.serialize_pem(), false);
    assert_eq!(
        parsed_key.borrow().private_key_der().unwrap().secret_der(),
        key_pair.serialize_der()
    );
}

#[test]
fn public_keys_accept_spki_and_legacy_rsa_containers() {
    // Deliberately non-cryptographic RSA integers (n=1, e=3). The public API
    // parses their ASN.1 container here; this is not signature validation.
    for (label, der) in [
        ("PUBLIC KEY", "MBowDQYJKoZIhvcNAQEBBQADCQAwBgIBAQIBAw=="),
        ("RSA PUBLIC KEY", "MAYCAQECAQM="),
    ] {
        let key = ssl::key_read_pem(&pem(label, der), true);
        assert!(key.borrow().private_key_der().is_none());
    }
    let spki = pem("PUBLIC KEY", "MBowDQYJKoZIhvcNAQEBBQADCQAwBgIBAQIBAw==");
    let legacy = pem("RSA PUBLIC KEY", "MAYCAQECAQM=");
    let certificate = pem("CERTIFICATE", "AQID");
    // Selecting an earlier legacy block via the strict fallback would reject
    // this mixed document. The typed SPKI selection must cross both sections.
    let key = ssl::key_read_pem(&format!("{certificate}{legacy}{spki}"), true);
    assert!(key.borrow().private_key_der().is_none());
    let invalid_spki = pem("PUBLIC KEY", "AQID");
    let key = ssl::key_read_pem(&format!("{spki}{invalid_spki}"), true);
    assert!(key.borrow().private_key_der().is_none());
    let malformed = pem("CERTIFICATE", "!!!!");
    assert!(key_error(&format!("{malformed}{spki}"), true).contains("Key.readPEM(public):"));
}

#[test]
fn private_keys_preserve_container_kind_and_bytes() {
    for label in ["RSA PRIVATE KEY", "PRIVATE KEY", "EC PRIVATE KEY"] {
        let input = format!("{}{}", pem("CERTIFICATE", "BAUG"), pem(label, "AQID"));
        let key = ssl::key_read_pem(&input, false);
        let der = key
            .borrow()
            .private_key_der()
            .expect("private key container");
        assert_eq!(der.secret_der(), &[1, 2, 3]);
        match (label, der) {
            ("RSA PRIVATE KEY", PrivateKeyDer::Pkcs1(_))
            | ("PRIVATE KEY", PrivateKeyDer::Pkcs8(_))
            | ("EC PRIVATE KEY", PrivateKeyDer::Sec1(_)) => {}
            _ => panic!("PEM label lost its private key encoding"),
        }
    }
    let input = format!(
        "{}{}",
        pem("PRIVATE KEY", "AQID"),
        pem("EC PRIVATE KEY", "BAUG")
    );
    let key = ssl::key_read_pem(&input, false);
    assert_eq!(
        key.borrow().private_key_der().unwrap().secret_der(),
        &[1, 2, 3]
    );
}

/// Haxe exceptions cross a dynamic boundary; immediately require the public
/// typed I/O error so parser errors cannot silently turn into Rust panics.
fn key_error(input: &str, is_public: bool) -> String {
    let error = hxrt::exception::catch_unwind(|| ssl::key_read_pem(input, is_public))
        .expect_err("invalid input must throw a catchable Haxe error");
    error
        .downcast_ref::<hxrt::io::Error>()
        .expect("typed haxe.io.Error")
        .to_haxe_string()
}

#[test]
fn missing_and_malformed_private_keys_remain_distinct_errors() {
    let missing = key_error(&pem("CERTIFICATE", "AQID"), false);
    assert!(missing.contains("Key.readPEM(private): no key found"));
    let malformed = key_error(&pem("PRIVATE KEY", "!!!!"), false);
    assert!(malformed.contains("Key.readPEM(private):"));
    assert!(!malformed.contains("no key found"));
    // An invalid earlier section must not be skipped in favor of a later key.
    let input = format!(
        "{}{}",
        pem("CERTIFICATE", "!!!!"),
        pem("PRIVATE KEY", "AQID")
    );
    assert!(key_error(&input, false).contains("Key.readPEM(private):"));
}
