//! Tests for the queue-screen view of the queue: play order and jumping.

use crate::models::{RepeatMode, Track};
use crate::queue::Queue;

fn track(id: &str) -> Track {
    Track {
        id: id.to_string(),
        title: id.to_string(),
        artist: "Mera Low".into(),
        album: Some("Harbour Tapes".into()),
        duration_ms: 180_000,
        artwork_url: None,
        provider: "local".into(),
        explicit: false,
        local_path: None,
    }
}

fn queue_of(ids: &[&str]) -> Queue {
    let mut q = Queue::new();
    q.set(ids.iter().map(|i| track(i)).collect(), 0);
    q
}

#[test]
fn in_order_is_insertion_order_when_unshuffled() {
    let q = queue_of(&["a", "b", "c"]);
    let ids: Vec<_> = q.in_order().iter().map(|t| t.id.as_str()).collect();
    assert_eq!(ids, ["a", "b", "c"]);
}

#[test]
fn in_order_follows_shuffle_and_still_holds_every_track() {
    let mut q = queue_of(&["a", "b", "c", "d", "e"]);
    q.set_shuffle(true, 42);
    let ids: Vec<_> = q.in_order().iter().map(|t| t.id.to_string()).collect();
    assert_eq!(ids.len(), 5, "every track is still in the queue");
    let mut sorted = ids.clone();
    sorted.sort();
    assert_eq!(sorted, ["a", "b", "c", "d", "e"]);
    assert_eq!(ids[0], "a", "the playing track stays at the front");
}

#[test]
fn jumping_to_a_position_selects_that_track() {
    let mut q = queue_of(&["a", "b", "c"]);
    let picked = q.jump_to(2).cloned();
    assert_eq!(picked.map(|t| t.id), Some("c".to_string()));
    assert_eq!(q.current().map(|t| t.id.as_str()), Some("c"));
}

#[test]
fn jumping_past_the_end_changes_nothing() {
    let mut q = queue_of(&["a", "b"]);
    assert!(q.jump_to(9).is_none());
    assert_eq!(q.current().map(|t| t.id.as_str()), Some("a"));
}

#[test]
fn jumping_then_next_continues_from_there() {
    let mut q = queue_of(&["a", "b", "c", "d"]);
    q.set_repeat(RepeatMode::Off);
    q.jump_to(1);
    assert_eq!(q.next().map(|t| t.id.as_str()), Some("c"));
}
