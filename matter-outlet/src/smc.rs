use std::ffi::{c_char, c_void};
use std::mem::offset_of;

const READ_BYTES: u8 = 5;
const READ_KEY_INFO: u8 = 9;
const SELECTOR: u32 = 2;
const FLOAT_TYPE: u32 = four_cc(b"flt ");

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct KeyInfo {
    size: u32,
    kind: u32,
    attributes: u8,
    padding: [u8; 3],
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct Message {
    key: u32,
    version: [u16; 3],
    padding_after_version: [u8; 2],
    limits: [u32; 4],
    info: KeyInfo,
    result: u8,
    status: u8,
    command: u8,
    padding_after_command: u8,
    index: u32,
    bytes: [u8; 32],
}

const _: () = {
    assert!(size_of::<Message>() == 80);
    assert!(offset_of!(Message, info) == 28);
    assert!(offset_of!(Message, command) == 42);
    assert!(offset_of!(Message, bytes) == 48);
};

#[link(name = "IOKit", kind = "framework")]
extern "C" {
    static mach_task_self_: u32;
    fn IOServiceMatching(name: *const c_char) -> *mut c_void;
    fn IOServiceGetMatchingService(port: u32, matching: *mut c_void) -> u32;
    fn IOServiceOpen(service: u32, task: u32, kind: u32, connection: *mut u32) -> i32;
    fn IOServiceClose(connection: u32) -> i32;
    fn IOObjectRelease(object: u32) -> i32;
    fn IOConnectCallStructMethod(
        connection: u32,
        selector: u32,
        input: *const c_void,
        input_size: usize,
        output: *mut c_void,
        output_size: *mut usize,
    ) -> i32;
}

const fn four_cc(code: &[u8; 4]) -> u32 {
    u32::from_be_bytes(*code)
}

pub struct SystemPower {
    connection: u32,
    info: KeyInfo,
}

impl SystemPower {
    const KEY: u32 = four_cc(b"PSTR");

    pub fn open() -> Option<Self> {
        let mut connection = 0;
        // SAFETY: IOServiceGetMatchingService consumes the matching dictionary; the service is released once.
        let opened = unsafe {
            let service = IOServiceGetMatchingService(0, IOServiceMatching(c"AppleSMC".as_ptr()));
            if service == 0 {
                return None;
            }
            let status = IOServiceOpen(service, mach_task_self_, 0, &mut connection);
            IOObjectRelease(service);
            status == 0
        };
        if !opened {
            return None;
        }
        let mut power = Self {
            connection,
            info: KeyInfo::default(),
        };
        power.info = power.call(READ_KEY_INFO)?.info;
        (power.info.kind == FLOAT_TYPE && power.info.size == 4).then_some(power)
    }

    pub fn watts(&self) -> Option<f32> {
        let reply = self.call(READ_BYTES)?;
        let watts = f32::from_le_bytes(reply.bytes[..4].try_into().ok()?);
        (watts.is_finite() && watts > 0.0 && watts < 1000.0).then_some(watts)
    }

    fn call(&self, command: u8) -> Option<Message> {
        let input = Message {
            key: Self::KEY,
            info: self.info,
            command,
            ..Message::default()
        };
        let mut output = Message::default();
        let mut size = size_of::<Message>();
        // SAFETY: both pointers are to live, correctly sized Message values.
        let status = unsafe {
            IOConnectCallStructMethod(
                self.connection,
                SELECTOR,
                (&raw const input).cast(),
                size,
                (&raw mut output).cast(),
                &mut size,
            )
        };
        (status == 0 && size == size_of::<Message>() && output.result == 0).then_some(output)
    }
}

impl Drop for SystemPower {
    fn drop(&mut self) {
        // SAFETY: the connection was opened by `open` and is closed once.
        unsafe { IOServiceClose(self.connection) };
    }
}
