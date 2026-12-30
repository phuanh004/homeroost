use std::cell::Cell;
use std::io::{Error, ErrorKind, Result};
use std::path::PathBuf;
use std::time::Instant;

use crate::identity::write_private;

const NOTICEABLE_MILLIWATTS: i64 = 500;
const LONGEST_SILENCE_SECS: u64 = 60;
const LONGEST_TRUSTED_GAP_SECS: f64 = 30.0;
const SAVE_EVERY_SECS: u64 = 60;

pub struct Meter {
    file: PathBuf,
    power: Cell<Option<i64>>,
    reported: Cell<(Option<i64>, Instant)>,
    measured_energy: Cell<f64>,
    saved_energy: Cell<f64>,
    last_sample: Cell<Option<Instant>>,
    last_save: Cell<Instant>,
}

impl Meter {
    pub fn load(file: PathBuf, now: Instant) -> Result<Self> {
        let saved = match std::fs::read_to_string(&file) {
            Ok(text) => {
                parse_energy(&text).ok_or_else(|| Error::new(ErrorKind::InvalidData, "energy file is damaged"))?
            }
            Err(error) if error.kind() == ErrorKind::NotFound => 0.0,
            Err(error) => return Err(error),
        };
        Ok(Self {
            file,
            power: Cell::new(None),
            reported: Cell::new((None, now)),
            measured_energy: Cell::new(saved),
            saved_energy: Cell::new(saved),
            last_sample: Cell::new(None),
            last_save: Cell::new(now),
        })
    }

    pub fn power(&self) -> Option<i64> {
        self.power.get()
    }

    pub fn saved_milliwatt_hours(&self) -> i64 {
        self.saved_energy.get() as i64
    }

    pub fn record(&self, watts: Option<f32>, now: Instant) {
        let milliwatts = watts.map(|watts| (watts * 1000.0) as i64);
        if let (Some(milliwatts), Some(last)) = (milliwatts, self.last_sample.get()) {
            let seconds = now.duration_since(last).as_secs_f64();
            if seconds <= LONGEST_TRUSTED_GAP_SECS {
                self.measured_energy
                    .update(|energy| energy + milliwatts as f64 * seconds / 3600.0);
            }
        }
        self.power.set(milliwatts);
        self.last_sample.set(milliwatts.map(|_| now));
    }

    pub fn should_report(&self, now: Instant) -> bool {
        let (reported, at) = self.reported.get();
        let changed = match (self.power.get(), reported) {
            (Some(new), Some(old)) => (new - old).abs() >= NOTICEABLE_MILLIWATTS,
            (new, old) => new != old,
        };
        let due = changed || now.duration_since(at).as_secs() >= LONGEST_SILENCE_SECS;
        if due {
            self.reported.set((self.power.get(), now));
        }
        due
    }

    pub fn save_if_due(&self, now: Instant) {
        if now.duration_since(self.last_save.get()).as_secs() >= SAVE_EVERY_SECS {
            self.save(now);
        }
    }

    pub fn save(&self, now: Instant) {
        self.last_save.set(now);
        let energy = (self.measured_energy.get() * 1000.0).round() / 1000.0;
        match write_private(&self.file, format!("{energy:.3}\n").as_bytes()) {
            Ok(()) => self.saved_energy.set(energy),
            Err(error) => log::error!("could not save energy: {error}"),
        }
    }
}

fn parse_energy(text: &str) -> Option<f64> {
    text.trim()
        .parse()
        .ok()
        .filter(|energy: &f64| energy.is_finite() && *energy >= 0.0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    fn meter(start: Instant) -> Meter {
        Meter::load(PathBuf::from("/nonexistent/energy"), start).unwrap()
    }

    #[test]
    fn energy_adds_up_and_ignores_sleep_gaps() {
        let start = Instant::now();
        let meter = meter(start);
        for tick in 0..=360 {
            meter.record(Some(10.0), start + Duration::from_secs(tick * 10));
        }
        assert!((meter.measured_energy.get() - 10_000.0).abs() < 1.0);
        meter.record(Some(10.0), start + Duration::from_secs(20_000));
        assert!((meter.measured_energy.get() - 10_000.0).abs() < 1.0);
    }

    #[test]
    fn reported_energy_never_goes_backwards_after_a_crash() {
        let start = Instant::now();
        let file = std::env::temp_dir().join(format!("homeroost-energy-{}", std::process::id()));
        let meter = Meter::load(file.clone(), start).unwrap();
        for tick in 0..=6 {
            meter.record(Some(60.0), start + Duration::from_secs(tick * 10));
        }
        assert_eq!(meter.saved_milliwatt_hours(), 0);
        meter.save_if_due(start + Duration::from_secs(60));
        meter.record(Some(60.0), start + Duration::from_secs(70));
        let reported = meter.saved_milliwatt_hours();
        assert!(reported >= 999);
        assert_eq!(
            Meter::load(file.clone(), start).unwrap().saved_milliwatt_hours(),
            reported
        );
        std::fs::write(&file, "junk").unwrap();
        assert!(Meter::load(file.clone(), start).is_err());
        std::fs::remove_file(file).unwrap();
    }

    #[test]
    fn missing_reading_is_never_zero() {
        let start = Instant::now();
        let meter = meter(start);
        meter.record(None, start);
        assert_eq!(meter.power(), None);
        meter.record(Some(9.5), start);
        meter.record(None, start + Duration::from_secs(10));
        assert_eq!(meter.power(), None);
    }

    #[test]
    fn small_changes_wait_and_large_ones_do_not() {
        let start = Instant::now();
        let at = |secs| start + Duration::from_secs(secs);
        let meter = meter(start);
        meter.record(Some(10.0), at(10));
        assert!(meter.should_report(at(10)));
        meter.record(Some(10.2), at(20));
        assert!(!meter.should_report(at(20)));
        meter.record(Some(11.0), at(30));
        assert!(meter.should_report(at(30)));
        assert!(meter.should_report(at(90)));
    }
}
