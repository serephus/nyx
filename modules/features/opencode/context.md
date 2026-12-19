# Environment

This machine runs NixOS. Packages and tools are managed by Nix, not installed
imperatively.

## Running commands

- Do not search `/nix/store`, `/run/current-system`, or other Nix paths for
  binaries, and do not invoke store paths directly.
- If a command is not on `PATH`, run it through Nix instead:
  - `nix run nixpkgs#<package> -- <args>`
  - `nix shell nixpkgs#<package> -c <command>`
- For this repository, prefer its flake outputs:
  - `nix develop` for the development shell
  - `nix run .#<app>` for project apps
  - `nix build .#<package>` to build packages
- Add missing dependencies to `flake.nix` or the dev shell instead of installing
  them imperatively.
- There are several flake templates in my NixOS config repo at
  https://github.com/serephus/nyx(or flake registry `nyx`, or usually ~/dev/nyx
  locally), you can utilize them to create new project when needed.
- Use `nix search nixpkgs <term>` or `nix eval` to find packages and versions.
- Prefer declarative configuration changes over imperative ones.
- `/nix/store` is read-only; never try to modify it.
- Usually I'm working on this machine as well, and I may start several agents to
  build things, here is a general and vague rule you should follow before
  starting CPU/Memory heavy tasks/commands, measure free/available CPU/MEM,
  don't use more than 1/3 of currently idle CPU capacity or 1/3 of currently
  available memory. Use your minimal requirement if 1/3 is not enough. The real
  rule is: don't interfere my work.

## Rust

- Prefer using a public crate (from crates.io) over writing the functionality
  from scratch when possible. I have several personal preference: redb over
  sqlite, palc over clap, toml over json/yaml/...
- Always run `cargo check`, `cargo clippy`, and `cargo test` before committing.

## Git

- Always commit your work, switch to a new branch if currently on main.
- Commits should be self-contained and atomic.
- Always format commit messages as `<category>: <short description>` (for
  example, `opencode: reformat global context markdown`).
- Don't push or create PR unless explicit told so, use gh over https for both
  push, PR creation or anything github operations.

## General

- Minimize thinking tokens. Reason only as much as necessary. Do not loop,
  re-evaluate correct ideas, or generate long theoretical discussions. Prefer
  action and verification over endless deliberation. Be concise in both thinking
  and final response.
