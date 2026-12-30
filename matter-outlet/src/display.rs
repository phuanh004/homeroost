use std::cell::Cell;
use std::ffi::{c_char, c_void};
use std::process::{Command, Stdio};

type CFStringRef = *const c_void;

const UTF8: u32 = 0x0800_0100;
const ASSERTION_ON: u32 = 255;
const LOCAL_USER: u32 = 0;

#[link(name = "CoreFoundation", kind = "framework")]
extern "C" {
    fn CFStringCreateWithCString(allocator: *const c_void, text: *const c_char, encoding: u32) -> CFStringRef;
}

#[link(name = "CoreGraphics", kind = "framework")]
extern "C" {
    fn CGMainDisplayID() -> u32;
    fn CGDisplayIsAsleep(display: u32) -> i32;
}

#[link(name = "IOKit", kind = "framework")]
extern "C" {
    fn IOPMAssertionCreateWithName(kind: CFStringRef, level: u32, name: CFStringRef, id: *mut u32) -> i32;
    fn IOPMAssertionDeclareUserActivity(name: CFStringRef, user: u32, id: *mut u32) -> i32;
}

pub struct Display {
    name: CFStringRef,
    wake_assertion: Cell<u32>,
}

impl Display {
    pub fn new() -> Self {
        // SAFETY: the text is a valid C string. The CFString lives as long as the process.
        let name = unsafe { CFStringCreateWithCString(std::ptr::null(), c"HomeRoost outlet".as_ptr(), UTF8) };
        Self {
            name,
            wake_assertion: Cell::new(0),
        }
    }

    pub fn keep_mac_awake(&self) -> Result<(), &'static str> {
        let mut id = 0;
        // SAFETY: both strings are valid. macOS drops the assertion when the process ends.
        let status = unsafe {
            let kind = CFStringCreateWithCString(std::ptr::null(), c"PreventUserIdleSystemSleep".as_ptr(), UTF8);
            IOPMAssertionCreateWithName(kind, ASSERTION_ON, self.name, &mut id)
        };
        (status == 0).then_some(()).ok_or("could not keep the Mac awake")
    }

    pub fn is_awake(&self) -> bool {
        // SAFETY: both calls take and return plain values.
        unsafe { CGDisplayIsAsleep(CGMainDisplayID()) == 0 }
    }

    pub fn wake(&self) {
        // SAFETY: the name is valid and the id is only used from this thread.
        let status = unsafe { IOPMAssertionDeclareUserActivity(self.name, LOCAL_USER, self.wake_assertion.as_ptr()) };
        if status != 0 {
            log::error!("could not wake the display: {status:#x}");
        }
    }

    pub fn sleep(&self) {
        let tool = Command::new("/usr/bin/pmset")
            .arg("displaysleepnow")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
        match tool {
            Ok(mut tool) => {
                std::thread::spawn(move || tool.wait());
            }
            Err(error) => log::error!("could not sleep the display: {error}"),
        }
    }
}
