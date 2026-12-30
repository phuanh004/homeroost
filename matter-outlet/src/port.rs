use std::net::{Ipv6Addr, UdpSocket};

const PREFERRED: u16 = 5540;
const ATTEMPTS: u16 = 20;

pub fn first_free() -> Option<u16> {
    first_free_from(PREFERRED)
}

fn first_free_from(start: u16) -> Option<u16> {
    (start..start.saturating_add(ATTEMPTS)).find(|port| UdpSocket::bind((Ipv6Addr::UNSPECIFIED, *port)).is_ok())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn taken_port_is_skipped() {
        let taken = UdpSocket::bind((Ipv6Addr::UNSPECIFIED, 0)).unwrap();
        let port = taken.local_addr().unwrap().port();
        assert_ne!(first_free_from(port), Some(port));
    }
}
