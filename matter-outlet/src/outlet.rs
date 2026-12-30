use std::cell::Cell;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use embassy_time::{Duration, Timer};
use rs_matter::dm::clusters::app::elec_energy_meas::{self, ElecEnergyMeasHooks, EnergyMeasurement, Timestamp};
use rs_matter::dm::clusters::app::elec_pwr_meas::{self, ElecPwrMeasHooks};
use rs_matter::dm::clusters::app::measurement::{MeasurementAccuracy, MeasurementAccuracyRange};
use rs_matter::dm::clusters::app::on_off::{self, EffectVariantEnum, OnOffHooks};
use rs_matter::dm::clusters::decl::electrical_energy_measurement as energy_cluster;
use rs_matter::dm::clusters::decl::electrical_power_measurement as power_cluster;
use rs_matter::dm::clusters::decl::globals::MeasurementTypeEnum;
use rs_matter::dm::Cluster;
use rs_matter::with;

use crate::display::Display;
use crate::display_state::{Action, DisplayState, Tick};
use crate::meter::Meter;
use crate::smc::SystemPower;

const SAMPLES_PER_READING: u32 = 5;
const SAMPLE_INTERVAL: Duration = Duration::from_secs(2);
const ENERGY_INTERVAL: Duration = Duration::from_secs(60);
const DISPLAY_INTERVAL: Duration = Duration::from_secs(2);
const MATTER_EPOCH_OFFSET: u64 = 946_684_800;
const MAX_MILLIWATTS: i64 = 1_000_000;
const MAX_MILLIWATT_HOURS: i64 = 1_000_000_000_000;

const fn estimate(
    kind: MeasurementTypeEnum,
    max: i64,
    ranges: &'static [MeasurementAccuracyRange],
) -> MeasurementAccuracy {
    MeasurementAccuracy {
        measurement_type: kind,
        measured: false,
        min_measured_value: 0,
        max_measured_value: max,
        ranges,
    }
}

pub struct PowerReading<'a> {
    pub sensor: SystemPower,
    pub meter: &'a Meter,
}

impl PowerReading<'_> {
    async fn average_watts(&self) -> Option<f32> {
        let (mut total, mut count) = (0.0, 0);
        for _ in 0..SAMPLES_PER_READING {
            if let Some(watts) = self.sensor.watts() {
                total += watts;
                count += 1;
            }
            Timer::after(SAMPLE_INTERVAL).await;
        }
        (count > 0).then(|| total / count as f32)
    }
}

impl ElecPwrMeasHooks for PowerReading<'_> {
    const CLUSTER: Cluster<'static> = power_cluster::FULL_CLUSTER
        .with_revision(3)
        .with_features(power_cluster::Feature::ALTERNATING_CURRENT.bits())
        .with_attrs(with!(required))
        .with_cmds(with!())
        .with_events(with!());
    const POWER_MODE: power_cluster::PowerModeEnum = power_cluster::PowerModeEnum::AC;
    const ACCURACY: &'static [MeasurementAccuracy] = &[estimate(
        MeasurementTypeEnum::ActivePower,
        MAX_MILLIWATTS,
        &[MeasurementAccuracyRange::percent(0, MAX_MILLIWATTS, 1000)],
    )];

    fn active_power(&self) -> Option<i64> {
        self.meter.power()
    }

    async fn run<F: Fn(elec_pwr_meas::OutOfBandMessage)>(&self, notify: F) {
        loop {
            let watts = self.average_watts().await;
            let now = Instant::now();
            self.meter.record(watts, now);
            self.meter.save_if_due(now);
            if self.meter.should_report(now) {
                notify(elec_pwr_meas::OutOfBandMessage::ActivePower);
            }
        }
    }
}

pub struct EnergyTotal<'a>(pub &'a Meter);

impl ElecEnergyMeasHooks for EnergyTotal<'_> {
    const CLUSTER: Cluster<'static> = energy_cluster::FULL_CLUSTER
        .with_revision(2)
        .with_features(
            energy_cluster::Feature::IMPORTED_ENERGY.bits() | energy_cluster::Feature::CUMULATIVE_ENERGY.bits(),
        )
        .with_attrs(with!(required; energy_cluster::AttributeId::CumulativeEnergyImported))
        .with_cmds(with!())
        .with_events(with!(energy_cluster::EventId::CumulativeEnergyMeasured));
    const ACCURACY: MeasurementAccuracy = estimate(
        MeasurementTypeEnum::ElectricalEnergy,
        MAX_MILLIWATT_HOURS,
        &[MeasurementAccuracyRange::percent(0, MAX_MILLIWATT_HOURS, 1000)],
    );

    fn cumulative_energy_imported(&self) -> Option<EnergyMeasurement> {
        Some(EnergyMeasurement::cumulative(
            self.0.saved_milliwatt_hours(),
            matter_now(),
        ))
    }

    async fn run<F: Fn(elec_energy_meas::OutOfBandMessage)>(&self, notify: F) {
        let mut reported = self.0.saved_milliwatt_hours();
        loop {
            Timer::after(ENERGY_INTERVAL).await;
            let energy = self.0.saved_milliwatt_hours();
            if energy != reported {
                reported = energy;
                notify(elec_energy_meas::OutOfBandMessage::CumulativeEnergyImported);
            }
        }
    }
}

fn matter_now() -> Timestamp {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .ok()
        .and_then(|unix| unix.as_secs().checked_sub(MATTER_EPOCH_OFFSET))
        .and_then(|seconds| u32::try_from(seconds).ok())
        .map_or_else(
            || Timestamp::systime(embassy_time::Instant::now().as_millis()),
            Timestamp::utc,
        )
}

pub struct DisplaySwitch {
    display: Display,
    state: Cell<Option<DisplayState>>,
}

impl DisplaySwitch {
    pub fn new(display: Display) -> Self {
        Self {
            display,
            state: Cell::new(None),
        }
    }

    fn perform(&self, action: Action) {
        match action {
            Action::Wake => self.display.wake(),
            Action::Sleep => self.display.sleep(),
        }
    }
}

impl OnOffHooks for DisplaySwitch {
    const ON_OFF: bool = true;
    const CLUSTER: Cluster<'static> = on_off::FULL_CLUSTER
        .with_revision(6)
        .with_features(on_off::Feature::LIGHTING.bits())
        .with_attrs(with!(
            required;
            on_off::AttributeId::OnOff
                | on_off::AttributeId::GlobalSceneControl
                | on_off::AttributeId::OnTime
                | on_off::AttributeId::OffWaitTime
                | on_off::AttributeId::StartUpOnOff
        ))
        .with_cmds(with!(
            on_off::CommandId::Off
                | on_off::CommandId::On
                | on_off::CommandId::Toggle
                | on_off::CommandId::OffWithEffect
                | on_off::CommandId::OnWithRecallGlobalScene
                | on_off::CommandId::OnWithTimedOff
        ));

    fn set_on_off(&self, on: bool) {
        // Without a state yet, this is the value restored at startup: it must follow the display, never drive it.
        let Some(mut state) = self.state.get() else { return };
        let action = state.command(on);
        self.state.set(Some(state));
        if let Some(action) = action {
            self.perform(action);
        }
    }

    async fn handle_off_with_effect(&self, _effect: EffectVariantEnum) {}

    async fn run<F: Fn(on_off::OutOfBandMessage)>(&self, notify: F) {
        let awake = self.display.is_awake();
        self.state.set(Some(DisplayState::new(awake)));
        notify(on_off::OutOfBandMessage::Update(awake));
        loop {
            Timer::after(DISPLAY_INTERVAL).await;
            let Some(mut state) = self.state.get() else { continue };
            let tick = state.tick(self.display.is_awake());
            self.state.set(Some(state));
            match tick {
                Tick::Nothing => {}
                Tick::Retry(action) => self.perform(action),
                Tick::Report(awake) => notify(on_off::OutOfBandMessage::Update(awake)),
            }
        }
    }
}
