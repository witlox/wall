//! Step 1 and 2: whether the owner signed this, and what it says (`I-S1`).

use crate::{Identity, Record, Refusal};
use libcrux_ed25519::verify;
use libcrux_sha2::sha256;
use plan::Plan;

/// Bytes that the plan key of this monitor signed. Only [`trust`] makes it.
pub struct Trusted<'a> {
    signed: &'a [u8],
    both: bool,
}

/// A plan that the owner signed. Only [`Trusted::read`] makes it.
pub struct Signed {
    /// What it says.
    pub plan: Plan,
    /// The digest of what was signed.
    pub digest: [u8; 32],
    /// Whether the key of the last accepted plan signed it as well (`I-S17`).
    pub both: bool,
    /// Keeps other modules from making one.
    _seal: (),
}

/// The seven places on the curve that are no key: anybody can sign for them. A
/// key that nobody has set, all zeros, is one of them.
const WEAK: [[u8; 32]; 7] = {
    // Lowest byte first. All of p - 1, p and p + 1 look like this in the middle.
    let mut near_p = [0xFF; 32];
    near_p[31] = 0x7F;
    let mut all = [
        [0; 32],
        [0; 32],
        near_p,
        near_p,
        near_p,
        ORDER_8,
        ORDER_8_TOO,
    ];
    all[1][0] = 1;
    all[2][0] = 0xEC;
    all[3][0] = 0xED;
    all[4][0] = 0xEE;
    all
};
const ORDER_8: [u8; 32] = [
    0x26, 0xE8, 0x95, 0x8F, 0xC2, 0xB2, 0x27, 0xB0, 0x45, 0xC3, 0xF4, 0x89, 0xF2, 0xEF, 0x98, 0xF0,
    0xD5, 0xDF, 0xAC, 0x05, 0xD3, 0xC6, 0x33, 0x39, 0xB1, 0x38, 0x02, 0x88, 0x6D, 0x53, 0xFC, 0x05,
];
const ORDER_8_TOO: [u8; 32] = [
    0xC7, 0x17, 0x6A, 0x70, 0x3D, 0x4D, 0xD8, 0x4F, 0xBA, 0x3C, 0x0B, 0x76, 0x0D, 0x10, 0x67, 0x0F,
    0x2A, 0x20, 0x53, 0xFA, 0x2C, 0x39, 0xCC, 0xC6, 0x4E, 0xC7, 0xFD, 0x77, 0x92, 0xAC, 0x03, 0x7A,
];

fn weak(key: &[u8; 32]) -> bool {
    let mut key = *key;
    key[31] &= 0x7F; // the sign, which changes nothing here
    WEAK.contains(&key)
}

/// Whether the plan key of this monitor signed these bytes. Both keys sign the
/// same bytes, so the two signatures can change places. A monitor with the other key
/// has another digest, and refuses the plan for that (`I-S13`).
pub fn trust<'a>(bytes: &'a [u8], own: &Identity, last: &Record) -> Result<Trusted<'a>, Refusal> {
    if weak(&own.key) {
        return Err(Refusal::Key);
    }
    let (first, rest) = bytes.split_first_chunk().ok_or(Refusal::Signature)?;
    let (second, signed) = rest.split_first_chunk().ok_or(Refusal::Signature)?;
    if verify(signed, &own.key, first).is_err() {
        return Err(Refusal::Signature);
    }
    let both = !weak(&last.key) && verify(signed, &last.key, second).is_ok();
    Ok(Trusted { signed, both })
}

impl Trusted<'_> {
    /// What the plan says.
    pub fn read(self) -> Result<Signed, Refusal> {
        Ok(Signed {
            plan: plan::read(self.signed).ok_or(Refusal::Layout)?,
            digest: sha256(self.signed),
            both: self.both,
            _seal: (),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn all_weak_keys_are_known_with_both_signs() {
        // In front of every signature by such a key stands one of the same places.
        for key in WEAK {
            for sign in [0, 0x80] {
                let mut key = key;
                key[31] |= sign;
                assert!(weak(&key), "{key:x?}");
            }
        }
        let forged = |key: &[u8; 32]| {
            (0..=255_u8).any(|message| {
                WEAK.iter().any(|place| {
                    let mut signature = [0; 64];
                    signature[..32].copy_from_slice(place);
                    verify(&[message], key, &signature).is_ok()
                })
            })
        };
        // The library takes forged signatures for those in their shortest form.
        assert_eq!(WEAK.iter().filter(|key| forged(key)).count(), 5);
        assert!(!forged(&[9; 32]) && !weak(&[9; 32]));
    }

    #[test]
    fn a_forged_signature_for_a_weak_old_key_does_not_count() {
        let (secret, mut key) = ([3; 32], [0; 32]);
        libcrux_ed25519::secret_to_public(&mut key, &secret);
        let own = Identity {
            machine: plan::Name::new([b'm'; 32]).expect("a name"),
            monitor: [0; 32],
            key,
        };
        let last = |key| Record {
            number: 1,
            digest: [0; 32],
            key,
        };
        // The key 1 takes this second signature for every text.
        let mut bytes = [0; 129];
        bytes[64] = 1;
        let mut weak = [0; 32];
        weak[0] = 1;
        verify(
            &bytes[128..],
            &weak,
            bytes[64..128].first_chunk().expect("64"),
        )
        .expect("taken");
        let signature = libcrux_ed25519::sign(&bytes[128..], &secret).expect("signed");
        bytes[..64].copy_from_slice(&signature);
        let answer = trust(&bytes, &own, &last(weak)).map(|trusted| trusted.both);
        assert_eq!(answer, Ok(false));

        // A real second signature does, and another key's does not.
        bytes[64..128].copy_from_slice(&signature);
        let both = |last: Record| trust(&bytes, &own, &last).map(|trusted| trusted.both);
        assert_eq!(both(last(key)), Ok(true));
        assert_eq!(both(last([9; 32])), Ok(false));
    }
}
