use std::num::NonZeroU8;

use rs_matter::dm::{AttrChangeNotifier, ClusterId, EndptId, EventEmitter, EventId, EventNumber, EventTLVWrite};
use rs_matter::error::Error;
use rs_matter::im::EventPriority;
use rs_matter::persist::KvBlobStoreAccess;
use rs_matter::Matter;

const APPLE_KEYCHAIN: u16 = 0x1384;

/// iOS pairs a keychain entry next to Apple Home and leaves it behind when the outlet is removed from Home.
pub struct KeychainLeftover {
    was_in_a_home: bool,
}

impl KeychainLeftover {
    pub fn new(vendors_at_start: &[u16]) -> Self {
        Self {
            was_in_a_home: !vendors_at_start.is_empty(),
        }
    }

    // During pairing the keychain entry can come first, so it is a leftover only after a home was seen.
    fn is_left(&mut self, vendors: &[u16]) -> bool {
        if vendors.iter().any(|vendor| *vendor != APPLE_KEYCHAIN) {
            self.was_in_a_home = true;
            return false;
        }
        std::mem::take(&mut self.was_in_a_home) && !vendors.is_empty()
    }

    pub fn remove(&mut self, matter: &Matter<'_>, kv: &impl KvBlobStoreAccess) {
        if !self.is_left(&vendors(matter)) {
            return;
        }
        let entries: Vec<NonZeroU8> = matter.with_state(|state| state.fabrics.iter().map(|f| f.fab_idx()).collect());
        for entry in entries {
            if let Err(error) = matter.remove_fabric(entry, None, kv, &() as &dyn AttrChangeNotifier, &NoEvents) {
                log::error!("could not remove the old pairing: {error}");
            }
        }
    }
}

pub fn vendors(matter: &Matter<'_>) -> Vec<u16> {
    matter.with_state(|state| state.fabrics.iter().map(|fabric| fabric.vendor_id()).collect())
}

struct NoEvents;

impl EventEmitter for NoEvents {
    fn emit_event<F>(&self, _: EndptId, _: ClusterId, _: EventId, _: EventPriority, _: F) -> Result<EventNumber, Error>
    where
        F: FnOnce(EventTLVWrite<'_>) -> Result<(), Error>,
    {
        Ok(0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const APPLE_HOME: u16 = 0x1349;

    #[test]
    fn keychain_entry_goes_after_the_home_does() {
        let mut leftover = KeychainLeftover::new(&[]);
        assert!(!leftover.is_left(&[APPLE_HOME, APPLE_KEYCHAIN]));
        assert!(leftover.is_left(&[APPLE_KEYCHAIN]));
        assert!(!leftover.is_left(&[]));
    }

    #[test]
    fn keychain_entry_stays_while_pairing() {
        let mut leftover = KeychainLeftover::new(&[]);
        assert!(!leftover.is_left(&[]));
        assert!(!leftover.is_left(&[APPLE_KEYCHAIN]));
        assert!(!leftover.is_left(&[APPLE_KEYCHAIN]));
        assert!(!leftover.is_left(&[APPLE_KEYCHAIN, APPLE_HOME]));
    }

    #[test]
    fn keychain_entry_from_before_a_restart_goes() {
        assert!(KeychainLeftover::new(&[APPLE_KEYCHAIN]).is_left(&[APPLE_KEYCHAIN]));
    }

    #[test]
    fn other_homes_keep_their_pairing() {
        let mut leftover = KeychainLeftover::new(&[APPLE_HOME, 0x6006]);
        assert!(!leftover.is_left(&[0x6006, APPLE_KEYCHAIN]));
        assert!(!leftover.is_left(&[0x6006]));
    }
}
