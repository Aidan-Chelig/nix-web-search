# nix-web-search

Interactive `nixpkgs` package search using the `search.nixos.org` backend.

It queries the web search API, shows results in `fzf`, and prints the selected
package attribute name so it composes well with other commands.

## Build

```bash
nix build .#default
```

Or explicitly:

```bash
nix build .#packages.x86_64-linux.default
```

## Run

```bash
nix run .#default -- chrome
```

Or prompt interactively:

```bash
nix run .#default
```

## Output

The command prints the selected nixpkgs attribute, for example:

```bash
chromedriver
```

That makes it easy to compose with `nix run`, `nix shell`, or wrapper commands.

## Supported systems

- `x86_64-linux`
- `aarch64-linux`
- `x86_64-darwin`
- `aarch64-darwin`
