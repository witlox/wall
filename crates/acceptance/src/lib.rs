//! For tests only: a machine in ordinary memory, and the hardware that walks page
//! tables, written from AMD's manuals and not from the code under test.

mod board;
mod draft;
mod walk;

pub use board::{Running, TABLES_AT, TestBoard};
pub use draft::{Draft, DraftBrick, DraftRange, name, public};
pub use walk::{Page, Walker, walk};
