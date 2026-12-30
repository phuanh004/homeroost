const TICKS_TO_SETTLE: u8 = 3;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Action {
    Wake,
    Sleep,
}

impl Action {
    fn reaching(awake: bool) -> Self {
        if awake {
            Self::Wake
        } else {
            Self::Sleep
        }
    }
}

#[derive(Debug, PartialEq)]
pub enum Tick {
    Nothing,
    Retry(Action),
    Report(bool),
}

#[derive(Clone, Copy)]
struct Target {
    awake: bool,
    ticks_left: u8,
}

#[derive(Clone, Copy)]
pub struct DisplayState {
    reported_awake: bool,
    target: Option<Target>,
}

impl DisplayState {
    pub fn new(awake: bool) -> Self {
        Self {
            reported_awake: awake,
            target: None,
        }
    }

    pub fn command(&mut self, awake: bool) -> Option<Action> {
        if self.target.map_or(self.reported_awake, |target| target.awake) == awake {
            return None;
        }
        self.target = Some(Target {
            awake,
            ticks_left: TICKS_TO_SETTLE,
        });
        Some(Action::reaching(awake))
    }

    pub fn tick(&mut self, awake: bool) -> Tick {
        if let Some(target) = &mut self.target {
            if target.awake != awake && target.ticks_left > 0 {
                target.ticks_left -= 1;
                return Tick::Retry(Action::reaching(target.awake));
            }
            let reached = target.awake == awake;
            self.target = None;
            self.reported_awake = awake;
            return if reached { Tick::Nothing } else { Tick::Report(awake) };
        }
        if awake == self.reported_awake {
            return Tick::Nothing;
        }
        self.reported_awake = awake;
        Tick::Report(awake)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn command_that_succeeds_is_not_reported_again() {
        let mut state = DisplayState::new(true);
        assert_eq!(state.command(false), Some(Action::Sleep));
        assert_eq!(state.tick(false), Tick::Nothing);
        assert_eq!(state.tick(false), Tick::Nothing);
    }

    #[test]
    fn quick_off_then_on_ends_awake_even_if_the_display_sleeps_late() {
        let mut state = DisplayState::new(true);
        assert_eq!(state.command(false), Some(Action::Sleep));
        assert_eq!(state.command(true), Some(Action::Wake));
        assert_eq!(state.tick(false), Tick::Retry(Action::Wake));
        assert_eq!(state.tick(true), Tick::Nothing);
    }

    #[test]
    fn display_that_never_sleeps_goes_back_to_on() {
        let mut state = DisplayState::new(true);
        state.command(false);
        for _ in 0..TICKS_TO_SETTLE {
            assert_eq!(state.tick(true), Tick::Retry(Action::Sleep));
        }
        assert_eq!(state.tick(true), Tick::Report(true));
        assert_eq!(state.tick(true), Tick::Nothing);
    }

    #[test]
    fn display_that_changes_by_itself_is_reported_once() {
        let mut state = DisplayState::new(true);
        assert_eq!(state.tick(false), Tick::Report(false));
        assert_eq!(state.tick(false), Tick::Nothing);
        assert_eq!(state.command(false), None);
        assert_eq!(state.tick(true), Tick::Report(true));
    }
}
