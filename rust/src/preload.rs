//! The preload planner (FEATURES.md, "Preload planner").
//!
//! Deciding *when* to resolve the next tracks' streams is a pure policy:
//! nothing before the user's choice of queue, nothing after a file being
//! fetched. The policy here — resolved while the current track still has a
//! good stretch left, so the hand-off costs no wait:
//!
//! * the next track resolves with 30 s left of the current one (or the last
//!   third of a short track);
//! * the one after that with 12 s left — by then the next one is buffered
//!   and the second can be resolved without competing for bandwidth;
//! * nothing beyond the next two: a queue the user edits anyway does not
//!   deserve three ahead-of-time fetches.

use serde::{Deserialize, Serialize};

/// One planned resolution: the queue offset (1 = the track after current) and
/// the position in the current track, in milliseconds, at which to resolve it.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct PreloadStep {
    pub queue_offset: u32,
    pub at_ms: u64,
}

/// The plan for the current track. Lookahead points, from the end of the
/// track backwards; steps whose time already passed report `at_ms` at the
/// current position so the caller resolves them immediately.
pub fn preload_plan(duration_ms: u64, position_ms: u64) -> Vec<PreloadStep> {
    if duration_ms == 0 {
        // Unknown length: the next track only, resolved now.
        return vec![PreloadStep {
            queue_offset: 1,
            at_ms: position_ms,
        }];
    }
    let lookaheads = [(30_000u64, 1u32), (12_000u64, 2u32)];
    let mut steps = Vec::new();
    for &(lookahead, offset) in &lookaheads {
        // Short tracks use the last third rather than a fixed 30 s.
        let window = (duration_ms / 3).max(1000).min(lookahead);
        let at = duration_ms.saturating_sub(window);
        if at <= position_ms {
            // Already inside (or past) the window: resolve now.
            steps.push(PreloadStep {
                queue_offset: offset,
                at_ms: position_ms,
            });
        } else {
            steps.push(PreloadStep {
                queue_offset: offset,
                at_ms: at,
            });
        }
    }
    steps
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_long_track_plans_two_resolves_near_its_end() {
        let steps = preload_plan(240_000, 0);
        assert_eq!(steps.len(), 2);
        assert_eq!(steps[0].queue_offset, 1);
        assert_eq!(steps[0].at_ms, 210_000, "30 s before the end");
        assert_eq!(steps[1].queue_offset, 2);
        assert_eq!(steps[1].at_ms, 228_000, "12 s before the end");
    }

    #[test]
    fn inside_a_window_the_step_is_due_immediately() {
        let steps = preload_plan(240_000, 220_000);
        assert_eq!(steps[0].at_ms, 220_000, "the first window has opened");
        assert_eq!(steps[1].at_ms, 228_000, "the second has not");
    }

    #[test]
    fn a_short_track_preloads_its_last_third() {
        // 30 s > a third of a 60 s track, so the last third wins.
        let steps = preload_plan(60_000, 0);
        assert_eq!(steps[0].at_ms, 40_000, "the last third of 60 s");
    }

    #[test]
    fn an_unknown_length_resolves_the_next_track_now() {
        let steps = preload_plan(0, 1234);
        assert_eq!(steps.len(), 1);
        assert_eq!(steps[0].queue_offset, 1);
        assert_eq!(steps[0].at_ms, 1234);
    }

    #[test]
    fn past_the_end_everything_is_due() {
        let steps = preload_plan(240_000, 300_000);
        assert!(steps.iter().all(|s| s.at_ms == 300_000));
    }
}
