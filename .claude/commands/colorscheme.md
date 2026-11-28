---
description: Switch the neovim + kitty colorscheme to a new theme
argument-hint: "<github-url-or-colorscheme-name>"
---

Switch the shared neovim + kitty colorscheme. `$ARGUMENTS` is either a GitHub URL to a
neovim colorscheme plugin (e.g. `https://github.com/sainnhe/gruvbox-material`) or a scheme
name to resolve (e.g. `kanagawa`, `rose-pine`) — if a name, find its canonical neovim
plugin repo first. `gh` is installed and authenticated on thoth — `gh api repos/<owner>/<repo>/git/trees/HEAD?recursive=1`
lists the files, and `gh api repos/<owner>/<repo>/contents/<path> -H 'Accept: application/vnd.github.raw'`
reads one (WebFetch works too).

thoth runs **Sway + Dux Shell (Wayland)** as its default session; i3 (X11) is the fallback
(`docs/desktop.md`). The Nix repo owns kitty, neovim and spotify-player; Dux owns its own
theme and wallpaper as runtime state outside the repo. Both halves are listed below.

## 1. Gather the theme

From the plugin repo, determine:

- the `:colorscheme` name (README install snippet is authoritative — it may differ from
  the repo name, e.g. `vim-moonfly-colors` → `moonfly`);
- the lazy.nvim spec (`owner/repo`), plus any `vim.g.*` options that pick a variant
  (sainnhe themes: `vim.g.<name>_background` / `_foreground`) — vimscript themes need these
  set in `init`, before the colorscheme loads;
- a **terminal palette** — 16 ANSI colors + background/foreground/cursor/selection.
  Check in order:
  1. an `extras/` dir in the repo (kitty > ghostty > alacritty/wezterm — all map
     straightforwardly onto kitty's `color0..15` + bg/fg/cursor/selection keys);
  2. hex values in the README;
  3. the theme's palette source file (`lua/**/palette.lua`, `autoload/<name>.vim`, or
     similar) — also check how it maps `:terminal` colors, and say so in the comment if
     normal and bright end up identical.

## 2. Apply (the Nix repo)

Work on a feature branch off `main` (never commit to `main`).

- `modules/home-manager/editor.nix` — three spots:
  - the header comment `# Theme: <name> (dark)`;
  - `install.colorscheme = { "<name>", "habamax" }` in the lazy.nvim setup;
  - the `nvim/lua/plugins/color.lua` spec: repo, `name`, `vim.g.*` options in `init`, and
    the `{ "LazyVim/LazyVim", opts = { colorscheme = "<name>" } }` line.
- `modules/home-manager/terminal.nix` — the kitty `settings` block: header comment,
  `background`/`foreground`/`cursor`/`url_color`/`selection_*`, `color0..15` (keep the
  `# black` … `# bright white` comments), and the tab/border colors (active tab/border
  use the theme's blue-ish accent; inactive use a near-background dark). Lowercase all hex.
  Note the palette's source in the block comment (e.g. `— from extras/ghostty/<name> upstream`).
- `modules/home-manager/spotify-player.nix` — `theme = "<name>"` in `app.toml` plus the
  `theme.toml` block, whose palette mirrors kitty's verbatim (component styles map onto the
  theme's own palette roles).
- `modules/home-manager/desktop.nix` (Sway, the default session) — the `client.*` lines in
  `extraConfig` are hardcoded hex. Map them: `focused` = the kitty accent, `focused_inactive`
  = alt surface, `unfocused` = background, `urgent` = the theme's red.
- `modules/home-manager/desktop-i3.nix` (X11 fallback) — the `palette` attrset near the top
  is the single source for i3 window borders (`client.*`), the i3bar `colors {}` block,
  i3status good/bad/degraded and rofi; only change its values. Map by role: `base`/`mantle`
  = bg/alt-bg, `text`/`subtext`/`muted` = fg and two dimmer greys, `surface` = selection bg,
  `overlay` = inactive border, `accent` = the kitty accent, `red`/`green`/`yellow` =
  error/ok/warning (pick readable ones, not near-background diff tints). Update the palette
  header comment. **The fallback is allowed to lag** — if it is left on the old theme, say so
  in that comment rather than leaving a stale "matches kitty/neovim" claim.
- i3bar — the `bar { colors { … } }` block in `desktop-i3.nix`'s `extraConfig` reads the
  palette, so the palette edit normally covers it. Read the block anyway: any hardcoded hex
  or new key there should become a `${palette.*}` reference. Check the bar text stays
  readable: `text`/`subtext` on `mantle`, and `base` on `accent`/`urgent`/`yellow`.
- Grep the repo for the *old* theme name to catch stragglers (lualine, docs, i3status).

## 3. Apply (Dux Shell, runtime state)

Dux is **not** configured from Nix — it keeps its theme in `~/.config/dms/settings.json`
and its wallpaper in `~/.local/state/dms/session.json`. Don't hand-edit those; drive them
through `dms ipc` (`dms ipc call settings get <key>` reads one back). Current state:

- `currentThemeCategory` / `currentThemeName` — `registry` + `custom` when a theme file is in use;
- `customThemeFile` — e.g. `~/.config/dms/themes/gruvboxMaterial/theme.json`;
- `registryThemeVariants` — e.g. `{"gruvboxMaterial": "medium"}`.

A theme file carries `dark`/`light` roles (`primary`, `secondary`, `surfaceText`, `outline`,
`error`, …) plus `variants.options[]` giving `surface`/`background`/`surfaceContainer*` per
hard/medium/soft. If the new scheme has no Dux theme, write one into
`~/.config/dms/themes/<id>/theme.json` from the same palette, then point Dux at it:

```sh
dms ipc call settings set customThemeFile "$HOME/.config/dms/themes/<id>/theme.json"
dms ipc call settings set currentThemeName custom
```

`dms ipc call theme dark|light|toggle` only switches mode, not the theme.

Optional, if the wallpaper should move with the theme — Dux **caches by path**, so an image
edited in place needs a clear first:

```sh
dms ipc call wallpaper clear && dms ipc call wallpaper set "$HOME/.config/pictures/<file>.png"
dms ipc call settings set lockScreenWallpaperPath "$HOME/.config/pictures/<file>.png"
```

Wallpapers are tracked in `dotfiles/pictures/` and declared in `desktop.nix`
(`xdg.configFile."pictures/<file>.png"`), so the path above survives a rebuild.

## 4. Verify & land

1. `alejandra` on the changed files only (`nix run nixpkgs#alejandra -- <files>`) — the repo
   isn't fully formatted, so `nix fmt .` reformats ~55 unrelated files.
2. `nixos-rebuild build --flake .#thoth` (or the active host) — no sudo.
3. Screenshot the result if the session is live (`grim -o eDP-1 <path>`) and look at it
   before claiming it landed.
4. Commit (`feat: switch colorscheme to <name>`), push, PR into `main`. Remind the user:
   the nvim plugin itself is fetched by lazy.nvim at runtime, so the first launch after
   `switch` needs network; kitty picks the palette up on `switch` + restart; Sway borders
   need `$mod+Shift+c` (reload); Dux theme changes apply immediately over IPC; i3
   borders/bar need `$mod+Shift+r` or a re-login, and rofi picks it up on next launch.
