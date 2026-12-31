# The workflow, and what changed from kiseki

It is kiseki's diamond (analyst, architect, adversary, implementer, auditor) with the Lean theorem moved to the
front and the files rewritten for Opus 5.6.

| kiseki | Here | Why |
|---|---|---|
| Lean arrives late, on finished code | the theorem comes first, and `Spec.lean` comes before the function | errors in meaning are cheapest there |
| Long root file with status and history | short `CLAUDE.md`, state only in `docs/status.md` | it is read in every session, and old state misleads |
| Roles switched by reading a role file | skills for the working roles, agents for the two reviewers | reviewers start without the author's reasoning |
| Integrator role | the adversary, asked about the seams | too little to integrate yet. Add it back at phase 3 |
| Rules in capitals, repeated | each rule once, with its reason | the newer models follow plain instructions, and emphasis makes them overdo it |
| Step-by-step procedures | the goal, the evidence it needs, and when to stop | the model plans the steps itself |
| "Do not touch the spec" as text | a permission prompt, approval hashes and a stop hook | what must hold should not depend on being remembered |

`settings.json` asks for Opus 5.6 at high effort. The adversary and the auditor run at extra high effort.
