//! Export tags (FEATURES.md, "Downloads + export with tags").
//!
//! Two formats carry the tags an export needs:
//!
//! * MP4 (m4a): metadata lives in `moov/udta/meta/ilst` as `©nam`/`©ART`/… `data`
//!   atoms. Writing them means rebuilding `moov`; since YouTube's m4a files put
//!   `moov` first, the rebuilt one moves to the end and a `free` box of exactly
//!   the old size takes its place — the chunk-offset table stays valid without
//!   being touched.
//! * Ogg (the remuxed Opus): the [`VorbisComment`] here is what the OpusTags
//!   page of [`crate::remux`] carries.

use serde::{Deserialize, Serialize};

/// The tags an export writes: the same set the player shows.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct VorbisComment {
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
}

impl VorbisComment {
    /// An OpusTags packet: magic, vendor, then the comment list.
    pub fn opus_tags_packet(&self) -> Vec<u8> {
        let vendor = b"sora export";
        let mut comments: Vec<(&[u8], &str)> = Vec::new();
        if let Some(t) = &self.title {
            comments.push((b"TITLE", t));
        }
        if let Some(a) = &self.artist {
            comments.push((b"ARTIST", a));
        }
        if let Some(al) = &self.album {
            comments.push((b"ALBUM", al));
        }
        let mut out = Vec::new();
        out.extend_from_slice(b"OpusTags");
        out.extend_from_slice(&(vendor.len() as u32).to_le_bytes());
        out.extend_from_slice(vendor);
        out.extend_from_slice(&(comments.len() as u32).to_le_bytes());
        for (key, value) in comments {
            let entry = format!("{}={}", String::from_utf8_lossy(key), value);
            out.extend_from_slice(&(entry.len() as u32).to_le_bytes());
            out.extend_from_slice(entry.as_bytes());
        }
        out
    }
}

// ── MP4 writing ────────────────────────────────────────────────────────────

fn box_bytes(kind: &[u8; 4], payload: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(8 + payload.len());
    out.extend_from_slice(&((8 + payload.len()) as u32).to_be_bytes());
    out.extend_from_slice(kind);
    out.extend_from_slice(payload);
    out
}

/// One `data` atom: UTF-8 text (flag 1).
fn data_atom(text: &str) -> Vec<u8> {
    let mut payload = Vec::with_capacity(9 + text.len());
    payload.push(0); // version
    payload.extend_from_slice(&[0, 0, 1]); // flags: UTF-8 text
    payload.extend_from_slice(&[0, 0, 0, 0]); // locale
    payload.extend_from_slice(text.as_bytes());
    box_bytes(b"data", &payload)
}

/// One iTunes metadata entry: `©nam` { data }.
fn ilst_entry(kind: &[u8; 4], text: &str) -> Vec<u8> {
    box_bytes(kind, &data_atom(text))
}

/// The `©nam`-style four-char codes for the tags this app writes.
const CODE_TITLE: [u8; 4] = [0xA9, b'n', b'a', b'm'];
const CODE_ARTIST: [u8; 4] = [0xA9, b'A', b'R', b'T'];
const CODE_ALBUM: [u8; 4] = [0xA9, b'a', b'l', b'b'];

/// A full `moov/udta/meta/ilst` chain, built from nothing: udta holds meta,
/// meta holds the mdir hdlr and the ilst, ilst holds the entries.
fn udta_box(comment: &VorbisComment) -> Vec<u8> {
    let mut ilst_payload = Vec::new();
    if let Some(t) = &comment.title {
        ilst_payload.extend(ilst_entry(&CODE_TITLE, t));
    }
    if let Some(a) = &comment.artist {
        ilst_payload.extend(ilst_entry(&CODE_ARTIST, a));
    }
    if let Some(al) = &comment.album {
        ilst_payload.extend(ilst_entry(&CODE_ALBUM, al));
    }
    let ilst = box_bytes(b"ilst", &ilst_payload);

    // hdlr: version/flags zero, pre_defined 'mdir', handler 'appl',
    // two reserved u32s, and the empty name string.
    let mut hdlr_payload = Vec::with_capacity(25);
    hdlr_payload.extend_from_slice(&0u32.to_be_bytes());
    hdlr_payload.extend_from_slice(b"mdir");
    hdlr_payload.extend_from_slice(b"appl");
    hdlr_payload.extend_from_slice(&0u32.to_be_bytes());
    hdlr_payload.extend_from_slice(&0u32.to_be_bytes());
    hdlr_payload.push(0);
    let hdlr = box_bytes(b"hdlr", &hdlr_payload);

    // meta is a full box: version/flags precede its children.
    let mut meta_payload = Vec::new();
    meta_payload.extend_from_slice(&0u32.to_be_bytes());
    meta_payload.extend_from_slice(&hdlr);
    meta_payload.extend_from_slice(&ilst);
    let meta = box_bytes(b"meta", &meta_payload);

    box_bytes(b"udta", &meta)
}

/// One top-level MP4 box, kept as raw bytes plus its extent.
#[derive(Debug, Clone, Copy)]
struct TopBox {
    kind: [u8; 4],
    start: usize,
    len: usize,
}

fn top_boxes(bytes: &[u8]) -> Vec<TopBox> {
    let mut out = Vec::new();
    let mut at = 0usize;
    while at + 8 <= bytes.len() {
        let size = u32::from_be_bytes(bytes[at..at + 4].try_into().unwrap()) as usize;
        if size < 8 || at + size > bytes.len() {
            break;
        }
        let kind: [u8; 4] = bytes[at + 4..at + 8].try_into().unwrap();
        out.push(TopBox {
            kind,
            start: at,
            len: size,
        });
        at += size;
    }
    out
}

#[cfg(test)]
fn kind_str(k: &[u8; 4]) -> String {
    String::from_utf8_lossy(k).to_string()
}

/// Write the tags into an MP4's `moov/udta/meta/ilst` and return the new file.
///
/// Any existing udta is replaced. When the original `moov` sits before the
/// `mdat`, it is moved to the end of the file and a `free` box of exactly its
/// old size takes its place, so every chunk offset in the sample tables stays
/// true without rewriting them.
pub fn tag_mp4(bytes: &[u8], comment: &VorbisComment) -> Result<Vec<u8>, String> {
    if comment.title.is_none() && comment.artist.is_none() && comment.album.is_none() {
        return Ok(bytes.to_vec());
    }
    let boxes = top_boxes(bytes);
    let moov = boxes
        .iter()
        .find(|b| b.kind == *b"moov")
        .ok_or("no moov box to carry the tags")?;
    let mdat_index = boxes.iter().position(|b| b.kind == *b"mdat");

    // Rebuild moov: every child but udta, then the new udta.
    let mut new_moov = Vec::new();
    for child in top_boxes(&bytes[moov.start + 8..moov.start + moov.len]) {
        if child.kind == *b"udta" {
            continue;
        }
        let absolute = moov.start + 8 + child.start;
        new_moov.extend_from_slice(
            bytes
                .get(absolute..absolute + child.len)
                .ok_or("truncated moov child")?,
        );
    }
    new_moov.extend_from_slice(&udta_box(comment));
    let new_moov = box_bytes(b"moov", &new_moov);

    let mut out = Vec::with_capacity(bytes.len() + new_moov.len());
    let move_to_end = mdat_index.is_some_and(|i| moov.start < boxes[i].start);
    for b in &boxes {
        if b.kind == *b"moov" {
            if move_to_end {
                // The free box takes moov's exact place: same size, zeroed.
                let mut free = Vec::with_capacity(b.len);
                free.extend_from_slice(&(b.len as u32).to_be_bytes());
                free.extend_from_slice(b"free");
                free.extend(std::iter::repeat_n(0u8, b.len - 8));
                out.extend_from_slice(&free);
            } else {
                out.extend_from_slice(&new_moov);
            }
        } else {
            out.extend_from_slice(bytes.get(b.start..b.start + b.len).ok_or("truncated box")?);
        }
    }
    if move_to_end {
        out.extend_from_slice(&new_moov);
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mp4(kind: &[u8; 4], payload: &[u8]) -> Vec<u8> {
        box_bytes(kind, payload)
    }

    fn join(parts: &[&[u8]]) -> Vec<u8> {
        parts.iter().flat_map(|p| p.iter()).copied().collect()
    }

    fn sample_file() -> (Vec<u8>, Vec<u8>) {
        // ftyp + moov(mvhd, trak) + mdat(payload)
        let mvhd = mp4(b"mvhd", &[0u8; 100]);
        let trak = mp4(b"trak", &[0u8; 40]);
        let moov = mp4(b"moov", &join(&[&mvhd, &trak]));
        let ftyp = mp4(b"ftyp", b"M4A ");
        let mdat_payload = b"the audio bytes".to_vec();
        let mdat = mp4(b"mdat", &mdat_payload);
        let mut file = Vec::new();
        file.extend_from_slice(&ftyp);
        file.extend_from_slice(&moov);
        file.extend_from_slice(&mdat);
        (file, mdat_payload)
    }

    fn comment() -> VorbisComment {
        VorbisComment {
            title: Some("Night Ferry".into()),
            artist: Some("Hana Oyama".into()),
            album: None,
        }
    }

    #[test]
    fn tags_land_in_an_ilst_at_the_end_of_the_file() {
        let (file, mdat_payload) = sample_file();
        let tagged = tag_mp4(&file, &comment()).unwrap();

        // Order: ftyp, free(old moov size), mdat, moov(new).
        let boxes = top_boxes(&tagged);
        let kinds: Vec<String> = boxes.iter().map(|b| kind_str(&b.kind)).collect();
        assert_eq!(kinds, ["ftyp", "free", "mdat", "moov"]);
        // The free box is exactly the old moov's size, so mdat stays put.
        assert_eq!(boxes[1].len, top_boxes(&file)[1].len);
        // The audio bytes are untouched.
        assert_eq!(
            &tagged[boxes[2].start + 8..boxes[2].start + boxes[2].len],
            &mdat_payload[..]
        );
        // And the tags are in the new moov.
        assert!(tagged.windows(11).any(|w| w == b"Night Ferry"));
        assert!(tagged.windows(10).any(|w| w == b"Hana Oyama"));
        // The new moov keeps the original children and adds udta.
        let moov = boxes.last().unwrap();
        let children = top_boxes(&tagged[moov.start + 8..moov.start + moov.len]);
        let child_kinds: Vec<String> = children.iter().map(|b| kind_str(&b.kind)).collect();
        assert_eq!(child_kinds, ["mvhd", "trak", "udta"]);
    }

    #[test]
    fn a_moov_already_at_the_end_is_replaced_in_place() {
        // ftyp + mdat + moov: nothing moves, no free box.
        let mvhd = mp4(b"mvhd", &[0u8; 100]);
        let moov = mp4(b"moov", &mvhd);
        let ftyp = mp4(b"ftyp", b"M4A ");
        let mdat = mp4(b"mdat", b"bytes");
        let mut file = Vec::new();
        file.extend_from_slice(&ftyp);
        file.extend_from_slice(&mdat);
        file.extend_from_slice(&moov);
        let tagged = tag_mp4(&file, &comment()).unwrap();
        let boxes = top_boxes(&tagged);
        let kinds: Vec<String> = boxes.iter().map(|b| kind_str(&b.kind)).collect();
        assert_eq!(kinds, ["ftyp", "mdat", "moov"]);
        assert!(tagged.windows(11).any(|w| w == b"Night Ferry"));
    }

    #[test]
    fn a_file_without_moov_cannot_be_tagged() {
        let ftyp = mp4(b"ftyp", b"M4A ");
        assert!(tag_mp4(&ftyp, &comment()).is_err());
    }

    #[test]
    fn an_empty_comment_leaves_the_file_alone() {
        let (file, _) = sample_file();
        assert_eq!(tag_mp4(&file, &VorbisComment::default()).unwrap(), file);
    }

    #[test]
    fn the_opus_tags_packet_is_a_real_one() {
        let packet = comment().opus_tags_packet();
        assert!(packet.starts_with(b"OpusTags"));
        // The TITLE comment, with its length prefix.
        let mut needle = (b"TITLE=Night Ferry".len() as u32).to_le_bytes().to_vec();
        needle.extend_from_slice(b"TITLE=Night Ferry");
        assert!(packet.windows(needle.len()).any(|w| w == needle));
    }
}
