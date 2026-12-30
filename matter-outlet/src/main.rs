#[cfg(not(all(target_os = "macos", target_arch = "aarch64")))]
compile_error!("homeroost-outlet supports Apple Silicon Macs only");

mod display;
mod display_state;
mod identity;
mod leftover;
mod meter;
mod outlet;
mod port;
mod smc;

use std::path::{Path, PathBuf};
use std::pin::pin;
use std::process::ExitCode;
use std::time::Instant;

use embassy_time::{Duration, Timer};
use rand::rngs::StdRng;
use rand::Rng;
use rs_matter::basic_info::BasicInfoConfig;
use rs_matter::crypto::{default_crypto, Crypto};
use rs_matter::dm::clusters::app::elec_energy_meas::{ElecEnergyMeasHandler, ElecEnergyMeasHooks};
use rs_matter::dm::clusters::app::elec_pwr_meas::{ElecPwrMeasHandler, ElecPwrMeasHooks};
use rs_matter::dm::clusters::app::on_off::{self, NoLevelControl, OnOffHandler, OnOffHooks};
use rs_matter::dm::clusters::app::power_topology::{self, PowerTopologyHandler};
use rs_matter::dm::clusters::desc::{self, ClusterHandler as _};
use rs_matter::dm::clusters::groups::{self, ClusterHandler as _};
use rs_matter::dm::clusters::identify::{self, IdentifyHandler};
use rs_matter::dm::devices::test::{DAC_PRIVKEY, TEST_DEV_ATT, TEST_DEV_DET};
use rs_matter::dm::devices::{DEV_TYPE_ELECTRICAL_SENSOR, DEV_TYPE_ON_OFF_PLUG_IN_UNIT};
use rs_matter::dm::endpoints::ROOT_ENDPOINT_ID;
use rs_matter::dm::networks::eth::EthNetwork;
use rs_matter::dm::networks::SysNetifs;
use rs_matter::dm::{Async, DataModel, Dataver, EmptyHandler, Endpoint, Node};
use rs_matter::pairing::{Spake2pVerifierPassword, Spake2pVerifierPasswordRef};
use rs_matter::persist::{DirKvBlobStore, KvBlobStoreAccess, VENDOR_KEYS_START};
use rs_matter::sc::pase::{CommWindowState, MAX_COMM_WINDOW_TIMEOUT_SECS};
use rs_matter::stack::eth::PreexistingEthernet;
use rs_matter::stack::net::std::StdNetStack;
use rs_matter::stack::MatterStack;
use rs_matter::transport::network::mdns::astro::AstroMdns;
use rs_matter::utils::init::InitMaybeUninit;
use rs_matter::{clusters, devices, root_endpoint, BasicCommData, DevCommData, Matter};
use static_cell::StaticCell;

use display::Display;
use identity::Identity;
use leftover::KeychainLeftover;
use meter::Meter;
use outlet::{DisplaySwitch, EnergyTotal, PowerReading};
use smc::SystemPower;

const OUTLET: u16 = 1;
const KILL_SWITCH: &str = "/tmp/homeroost.disable";
const HOUSEKEEPING_INTERVAL: Duration = Duration::from_secs(5);
const STACK_BYTES: usize = 32 * 1024;
static STACK: StaticCell<MatterStack<STACK_BYTES, EthNetwork>> = StaticCell::new();

const NODE: Node<'static> = Node {
    endpoints: &[
        root_endpoint!(eth),
        Endpoint::new(
            OUTLET,
            devices!(DEV_TYPE_ON_OFF_PLUG_IN_UNIT, DEV_TYPE_ELECTRICAL_SENSOR),
            clusters!(
                desc::DescHandler::CLUSTER,
                identify::CLUSTER,
                groups::GroupsHandler::CLUSTER,
                DisplaySwitch::CLUSTER,
                power_topology::CLUSTER,
                <PowerReading as ElecPwrMeasHooks>::CLUSTER,
                <EnergyTotal as ElecEnergyMeasHooks>::CLUSTER
            ),
        ),
    ],
};

struct StderrLog;

impl log::Log for StderrLog {
    fn enabled(&self, metadata: &log::Metadata) -> bool {
        metadata.level() <= log::Level::Warn
    }
    fn log(&self, record: &log::Record) {
        if self.enabled(record.metadata()) {
            eprintln!("{} {}: {}", record.level(), record.target(), record.args());
        }
    }
    fn flush(&self) {}
}

fn main() -> ExitCode {
    let _ = log::set_logger(&StderrLog).map(|()| log::set_max_level(log::LevelFilter::Warn));
    let mut arguments = std::env::args_os().skip(1);
    let (Some(folder), None) = (arguments.next().map(PathBuf::from), arguments.next()) else {
        eprintln!("Usage: homeroost-outlet <state folder>");
        return ExitCode::from(2);
    };
    match run(&folder) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("homeroost-outlet: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run(folder: &Path) -> Result<(), Box<dyn std::error::Error>> {
    if Path::new(KILL_SWITCH).exists() {
        eprintln!("homeroost-outlet: disabled by {KILL_SWITCH}");
        return Ok(());
    }
    let sensor = SystemPower::open().ok_or("this Mac does not report its power use")?;
    identity::make_new_files_private();
    identity::create_private_folder(folder)?;
    identity::create_private_folder(&folder.join("matter"))?;
    let identity = Identity::load_or_create(folder)?;
    identity::write_private(&folder.join("pairing-code"), identity.qr_payload().as_bytes())?;
    let display = Display::new();
    display.keep_mac_awake()?;

    let meter = Meter::load(folder.join("energy"), Instant::now())?;
    let identity: &'static Identity = Box::leak(Box::new(identity));
    let stack = STACK.uninit().init_with(MatterStack::init_with_port(
        Box::leak(Box::new(device_details(identity))),
        commissioning(identity),
        &TEST_DEV_ATT,
        port::first_free().ok_or("no free network port")?,
    ));
    let store = DirKvBlobStore::new(folder.join("matter"));
    let crypto = default_crypto(rand::make_rng::<StdRng>(), DAC_PRIVKEY);
    let mut random = crypto.rand()?;
    let kv = stack.kv(store);
    stack.matter().startup(&kv)?;

    let switch: OnOffHandler<_, NoLevelControl> = OnOffHandler::new_standalone(
        Dataver::new_rand(&mut random),
        OUTLET,
        VENDOR_KEYS_START + 0x10,
        DisplaySwitch::new(display),
    );
    let power = ElecPwrMeasHandler::new(
        Dataver::new_rand(&mut random),
        OUTLET,
        PowerReading { sensor, meter: &meter },
    );
    let energy = ElecEnergyMeasHandler::new(Dataver::new_rand(&mut random), OUTLET, EnergyTotal(&meter));

    let matter = pin!(stack.run_eth(
        PreexistingEthernet::new(StdNetStack::new(), SysNetifs, &(), AstroMdns::new()),
        &crypto,
        data_model(stack.matter(), random, &switch, power, energy),
        &kv,
        (),
    ));
    let result = futures_lite::future::block_on(futures_lite::future::or(async { Ok(matter.await?) }, async {
        stay_pairable_until_disabled(stack.matter(), &crypto, &kv).await;
        Ok(())
    }));
    meter.save(Instant::now());
    result
}

async fn stay_pairable_until_disabled<C: Crypto>(matter: &Matter<'_>, crypto: &C, kv: &impl KvBlobStoreAccess) {
    let mut leftover = KeychainLeftover::new(&leftover::vendors(matter));
    while !Path::new(KILL_SWITCH).exists() {
        leftover.remove(matter, kv);
        if !matter.has_fabrics() && matches!(matter.comm_window_state(), CommWindowState::Closed) {
            if let Err(error) = matter.open_basic_comm_window(MAX_COMM_WINDOW_TIMEOUT_SECS, crypto, &()) {
                log::error!("could not open pairing: {error}");
            }
        }
        Timer::after(HOUSEKEEPING_INTERVAL).await;
    }
}

fn device_details(identity: &Identity) -> BasicInfoConfig<'_> {
    BasicInfoConfig {
        vid: identity::VENDOR_ID,
        pid: identity::PRODUCT_ID,
        vendor_name: "HomeRoost",
        product_name: "Mac Outlet",
        device_name: "HomeRoost Mac",
        serial_no: &identity.serial,
        device_type: Some(DEV_TYPE_ON_OFF_PLUG_IN_UNIT.dtype),
        ..TEST_DEV_DET
    }
}

fn commissioning(identity: &Identity) -> DevCommData<'static> {
    let passcode = identity.passcode.to_le_bytes();
    DevCommData::Passcode(BasicCommData {
        password: Spake2pVerifierPassword::new_from_ref(Spake2pVerifierPasswordRef::new(&passcode)),
        discriminator: identity.discriminator,
    })
}

fn data_model<'a>(
    matter: &'a Matter<'a>,
    mut random: impl Rng + Copy + 'a,
    switch: &'a OnOffHandler<'a, DisplaySwitch, NoLevelControl>,
    power: ElecPwrMeasHandler<PowerReading<'a>>,
    energy: ElecEnergyMeasHandler<EnergyTotal<'a>>,
) -> impl DataModel + 'a {
    (
        NODE,
        EmptyHandler
            .chain(
                |e, _| e == ROOT_ENDPOINT_ID,
                Async(MatterStack::<0, EthNetwork>::root_handler(matter, &(), random)),
            )
            .chain(
                |e, c| e == OUTLET && c == desc::DescHandler::CLUSTER.id,
                Async(desc::DescHandler::new(Dataver::new_rand(&mut random)).adapt()),
            )
            .chain(
                |e, c| e == OUTLET && c == identify::CLUSTER.id,
                Async(<IdentifyHandler>::new(Dataver::new_rand(&mut random)).adapt()),
            )
            .chain(
                |e, c| e == OUTLET && c == groups::GroupsHandler::CLUSTER.id,
                Async(groups::GroupsHandler::new(Dataver::new_rand(&mut random), matter).adapt()),
            )
            .chain(
                |e, c| e == OUTLET && c == DisplaySwitch::CLUSTER.id,
                Async(on_off::HandlerAdaptor(switch)),
            )
            .chain(
                |e, c| e == OUTLET && c == power_topology::CLUSTER.id,
                Async(PowerTopologyHandler::new(Dataver::new_rand(&mut random)).adapt()),
            )
            .chain(
                |e, c| e == OUTLET && c == <PowerReading as ElecPwrMeasHooks>::CLUSTER.id,
                Async(power.adapt()),
            )
            .chain(
                |e, c| e == OUTLET && c == <EnergyTotal as ElecEnergyMeasHooks>::CLUSTER.id,
                Async(energy.adapt()),
            ),
    )
}
