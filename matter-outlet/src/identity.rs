use std::fs::{self, OpenOptions, Permissions};
use std::io::{Error, ErrorKind, Result, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::Path;

use rand::RngExt;

pub const VENDOR_ID: u16 = 0xFFF1;
pub const PRODUCT_ID: u16 = 0x8001;
const ON_NETWORK: u128 = 1 << 2;
const BASE38: &[u8; 38] = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-.";

#[derive(Debug, PartialEq)]
pub struct Identity {
    pub passcode: u32,
    pub discriminator: u16,
    pub serial: String,
}

impl Identity {
    pub fn load_or_create(folder: &Path) -> Result<Self> {
        let file = folder.join("identity");
        match fs::read_to_string(&file) {
            Ok(text) => Self::parse(&text)
                .ok_or_else(|| Error::new(ErrorKind::InvalidData, "identity file is damaged, reset the outlet")),
            Err(error) if error.kind() == ErrorKind::NotFound => {
                let identity = Self::random();
                let text = format!("{} {} {}\n", identity.passcode, identity.discriminator, identity.serial);
                write_private(&file, text.as_bytes())?;
                Ok(identity)
            }
            Err(error) => Err(error),
        }
    }

    fn random() -> Self {
        let mut random = rand::rng();
        let passcode = loop {
            let code = random.random_range(1..=99_999_998);
            if is_allowed(code) {
                break code;
            }
        };
        Self {
            passcode,
            discriminator: random.random_range(0..4096),
            serial: format!("{:016x}", random.random::<u64>()),
        }
    }

    fn parse(text: &str) -> Option<Self> {
        let mut fields = text.split_whitespace();
        let identity = Self {
            passcode: fields.next()?.parse().ok()?,
            discriminator: fields.next()?.parse().ok()?,
            serial: fields.next()?.to_owned(),
        };
        (is_allowed(identity.passcode) && identity.discriminator < 4096 && !identity.serial.is_empty())
            .then_some(identity)
    }

    pub fn qr_payload(&self) -> String {
        let bits = (VENDOR_ID as u128) << 3
            | (PRODUCT_ID as u128) << 19
            | ON_NETWORK << 37
            | (self.discriminator as u128) << 45
            | (self.passcode as u128) << 57;
        let bytes = &bits.to_le_bytes()[..11];
        let mut text = String::from("MT:");
        for chunk in bytes.chunks(3) {
            let mut value = chunk.iter().rev().fold(0u32, |value, byte| value << 8 | *byte as u32);
            for _ in 0..[2, 4, 5][chunk.len() - 1] {
                text.push(BASE38[(value % 38) as usize] as char);
                value /= 38;
            }
        }
        text
    }
}

fn is_allowed(passcode: u32) -> bool {
    (1..=99_999_998).contains(&passcode)
        && !passcode.is_multiple_of(11_111_111)
        && ![12_345_678, 87_654_321].contains(&passcode)
}

extern "C" {
    fn umask(mask: u16) -> u16;
}

pub fn make_new_files_private() {
    // SAFETY: umask only changes this process and cannot fail.
    unsafe { umask(0o077) };
}

pub fn create_private_folder(folder: &Path) -> Result<()> {
    fs::DirBuilder::new().recursive(true).mode(0o700).create(folder)?;
    fs::set_permissions(folder, Permissions::from_mode(0o700))
}

pub fn write_private(file: &Path, content: &[u8]) -> Result<()> {
    let staged = file.with_extension("new");
    let mut output = OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(0o600)
        .open(&staged)?;
    output.set_permissions(Permissions::from_mode(0o600))?;
    output.write_all(content)?;
    output.sync_all()?;
    fs::rename(staged, file)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn qr_payload_matches_matter_js() {
        let identity = Identity {
            passcode: 20202021,
            discriminator: 3840,
            serial: "x".into(),
        };
        assert_eq!(identity.qr_payload(), include_str!("../tests/qr-payload.txt").trim());
    }

    #[test]
    fn existing_folder_and_files_become_private() {
        let folder = std::env::temp_dir().join(format!("homeroost-outlet-{:x}", rand::rng().random::<u64>()));
        fs::create_dir(&folder).unwrap();
        fs::write(folder.join("energy.new"), "old").unwrap();
        create_private_folder(&folder).unwrap();
        write_private(&folder.join("energy"), b"1").unwrap();
        let mode = |path: &Path| fs::metadata(path).unwrap().permissions().mode() & 0o777;
        assert_eq!((mode(&folder), mode(&folder.join("energy"))), (0o700, 0o600));
        fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn trivial_passcodes_are_refused() {
        for code in [0, 11_111_111, 88_888_888, 99_999_999, 12_345_678, 87_654_321] {
            assert!(!is_allowed(code), "{code}");
        }
        assert!(is_allowed(20202021));
    }

    #[test]
    fn identity_survives_a_restart_and_damage_is_reported() {
        let folder = std::env::temp_dir().join(format!("homeroost-outlet-{:x}", rand::rng().random::<u64>()));
        create_private_folder(&folder).unwrap();
        let first = Identity::load_or_create(&folder).unwrap();
        assert_eq!(Identity::load_or_create(&folder).unwrap(), first);
        fs::write(folder.join("identity"), "11111111 1 x").unwrap();
        assert!(Identity::load_or_create(&folder).is_err());
        fs::remove_dir_all(folder).unwrap();
    }
}
