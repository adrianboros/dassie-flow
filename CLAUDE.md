# Dassie Flow: rules for working in this repository

This repository is **public** from its first commit. Write everything for a reader who has only
this repository and Dassie's own. See `README.md` for what the project is and how it is laid out.

## Rules for every piece of work

- **Three labels, never mixed.** Every statement in notes, evidence and reports is *source* (Dassie
  spec or code, with path and revision), *inference*, or *runtime observation* (with the run log in
  `evidence/`). *Verified* means source, *inferred* means inference, *untested* is an inference
  waiting for a run.
- **Nothing real.** Test assets, synthetic participants and fixture data only. No personal data,
  no real keys, no production system, no real money.
- **Only what is here and in Dassie.** Do not quote, summarise or link material that is not public.
  If a task needs a fact from elsewhere, state it on its own terms with its label.
- **Every work session ends with an *As built* record** in `as-built/` (template in
  `as-built/README.md`). Its last three lines record AI use: the model and what it was asked to do;
  what it got wrong or a person corrected; the session's token use or cost as the tool reports it.
  A session without them is not done.
- **Reusable outputs are TypeScript or language-neutral** (JSON, Markdown, plain HTTP), so others
  can pick them up without a particular stack.

## Dassie itself

- The Dassie checkout sits next to this repository (`../dassie`) at the revision pinned in
  `README.md`. Before touching it, read its `AGENTS.md` and `CLAUDE.md`; its rules apply inside it.
- Never change Dassie outside a local branch. A change worth keeping is exported to `patches/`
  as a patch, with the commit it applies to.

## Commits

- One line, Conventional Commits: `type(scope): subject`, imperative, lowercase, no full stop, at
  most 72 characters. Types: `feat`, `fix`, `docs`, `test`, `refactor`, `chore`, `build`, `ci`.
- No AI co-author trailers: AI use is recorded in the *As built* record instead.
- A session that only prepares or checks work ends with its checks green and a summary; the
  session that reviews it commits.
