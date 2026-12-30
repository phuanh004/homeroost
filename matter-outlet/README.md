# HomeRoost outlet

Shows this Mac in Apple Home as an outlet with live watts. **In development.** In the app under Experimental settings.

- Apple Silicon only. Runs as the signed-in user, without admin rights, and works with SIP on.
- **Watts** come from the Mac's own sensor (`PSTR`), averaged over 10 seconds. They are an estimate. Apple Home shows them from iOS 27.
- **Off** sleeps the display and keeps the Mac awake. **On** wakes it.
- `/tmp/homeroost.disable` stops it.

```bash
cargo build --release --locked
./target/release/homeroost-outlet <state folder>
```

Install it for the signed-in user, without admin rights. It starts at sign-in and restarts after a crash:

```bash
../scripts/outlet.sh install ./target/release/homeroost-outlet
../scripts/outlet.sh status
../scripts/outlet.sh uninstall                    # keeps the pairing
../scripts/outlet.sh uninstall --forget-pairing   # also deletes it
```

After `/tmp/homeroost.disable` is removed, sign in again or run `install` again to start it.

The state folder is private to the user. `pairing-code` in it is the text for the QR code.

Built with [rs-matter](https://github.com/project-chip/rs-matter) (Apache-2.0).
