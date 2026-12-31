ANNEAL := 0.2.0-alpha.17

.PHONY: all check test verify setup site approve approved
all: check test
	python3 verification/verify.py theorem bridge

check:
	python3 verification/check.py
	python3 verification/check.py --self-test

test:
	cargo fmt --all --check
	cargo clippy --workspace --all-targets --locked -- -D warnings
	cargo test --workspace --locked --quiet

verify:
	python3 verification/verify.py

# Needs mdbook. The result is in target/site/book.
site:
	python3 docs/site.py

setup:
	cargo install --locked cargo-anneal@$(ANNEAL)
	cargo anneal setup

# For the owner: records that the statement files say what you mean.
approve:
	python3 verification/check.py --approve

approved:
	python3 verification/check.py --require-approval
