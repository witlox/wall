---
paths:
  - "verification/**"
---
# Lean and Anneal

- `Statement.lean` and `Spec.lean` say what is claimed, `Proof.lean` shows it. Keep proof detail out of the first
  two, because the owner has to be able to read them.
- `sorry`, `native_decide` and new axioms are refused by the checks. While working, use a scratch copy.
- A new theorem that counts goes into `manifest.json`. Pair it with an example that shows it is not empty.
- No Rust in this folder. Anneal reads the function from `crates/`, so that the proof is about the code that runs.
- Anneal at this version handles functions over integers and booleans. No slices, pointers, or assembly. Move the
  loop outside and prove one step.
- `python3 verification/verify.py theorem` takes seconds. Pass a unit's name to check only that unit.
