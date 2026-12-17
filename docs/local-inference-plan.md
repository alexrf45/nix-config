# Local inference — evaluation and build plan

> **Status: planning, nothing bought or built.** Written 2026-12-17. Hardware prices
> and Asahi/ROCm status were current that day and move fast — re-verify before buying.

Goal: private, local inference for **vault automation** (titling, tagging, link
suggestion, summarising `inbox/` captures) and **research**, reachable from any of
fr3d's devices and no one else's.

## 1. Why thoth isn't the machine

Token generation speed is `memory bandwidth / model size`. Everything follows from that.

thoth measured (2026-12-17):

| | |
|---|---|
| CPU | i5-1155G7 — 4C/8T, 2.5 → 4.5 GHz, Tiger Lake-UP3 (15–28 W) |
| ISA | AVX-512 **with VNNI** — int8 acceleration, used by llama.cpp |
| RAM | **8 GiB (DIMM A) + 32 GiB (DIMM B), both DDR4-3200** |
| GPU | Iris Xe G7, no dedicated VRAM; Mesa `intel_icd` Vulkan present |
| Swap | none |

The 8+32 split puts the memory controller in **Intel flex mode**:

| Region | Size | Width | Peak | Realistic |
|---|---|---|---|---|
| Interleaved (2x the smaller stick) | 16 GiB | 128-bit | 51.2 GB/s | ~33 GB/s |
| Channel B alone | 24 GiB | 64-bit | 25.6 GB/s | ~17 GB/s |

Page placement isn't controllable, so anything large spans both and blends to
**~23 GB/s**. Measured generation on thoth, Q4_K_M:

| Model | Size | tok/s |
|---|---|---|
| 3–4B dense | ~2.3 GB | 12–15 |
| 7–8B dense | ~4.7 GB | 5–7 |
| 14B dense | ~8.5 GB | ~3 |
| Qwen3-30B-A3B (MoE) | ~18 GB | 10–12 |

Two structural problems, not fixable in software:

- **The 7–8B dense tier is a dead zone** — slower than reading speed and no better
  than the MoE, which runs twice as fast. MoE wins because it reads only ~1.9 GB
  per token regardless of total size.
- **Prefill is compute-bound, not bandwidth-bound.** On 4 cores, 8K tokens of notes
  costs 2–4 minutes before the first output token. Fine for short captures; fatal
  for research over the vault. Vulkan offload to the Iris Xe helps *here* (~2–4x)
  and barely touches generation.

Plus 15–28 W in a thin chassis: sustained inference thermal-throttles to near base clock.

**Possible cheap mitigation, if ptah is deferred:** replacing the 8 GB stick with a
matched 32 GB module gives 64 GB symmetric dual-channel at 51.2 GB/s across the whole
range — ~2x on every row above for ~$60–80. Check first whether DIMM A is socketed:

```bash
sudo dmidecode -t 17 | grep -E "Locator: DIMM|Form Factor|Type:"
```

Tiger Lake thin-and-lights often solder the base 8 GB, in which case flex mode is permanent.

## 2. Options rejected

**MacBook Pro M5 Max** (614 GB/s, 128 GB, ~$4,699) — the fastest portable option by
roughly 2.4x, and **it cannot run NixOS**. Asahi reached official M3 support around
Sept 2026; M4/M5 have no installer and no GPU driver, with 2027 the earliest estimate.
Taking it means macOS. `nix-darwin` + home-manager would carry most of
`modules/home-manager/`, but `modules/nixos/`, SOPS activation, and the libvirt lab
are all lost. Too much of this repo is that layer.

**RTX 5090 laptop** — 24 GB GDDR7 at 896 GB/s. Fastest for anything under 24 GB,
useless above it. The 24 GB ceiling disqualifies it for frontier open weights.

**Strix Halo laptop** (ASUS ROG Flow Z13 128 GB ~$3,300; HP ZBook Ultra G1a 128 GB
~$5,900–8,300) — viable and Linux-friendly, but thermally throttled versus a desktop
box at the same or higher price. Only worth it if inference on a plane is a real need.

## 3. Decision: mini PC as a second NixOS host

A Strix Halo box on the tailnet. thoth stays exactly as it is and becomes a client.

**Correction worth recording:** an earlier $1,500–2,000 estimate for these boxes was
outdated launch pricing. The DRAM shortage repriced the category. At 128 GB a mini PC
is at *price parity* with the cheapest 128 GB laptop. The case rests on **sustained
performance and leaving thoth alone**, not on cost.

### Prices (read 13–17 Dec 2026, volatile)

| Machine | RAM | Storage | Price | Notes |
|---|---|---|---|---|
| **Framework Desktop DIY** | 64 GB | none | **$1,959** | best value; BYO SSD (~$80–120) |
| GMKtec EVO-X2 | 64 GB | 1 TB | $2,199 | cheapest 64 GB turnkey |
| **Framework Desktop DIY** | 128 GB | none | **$3,449** | mainboard reusable later |
| NIMO AI Mini PC | 128 GB | 1 TB | $3,499 | |
| GMKtec EVO-X2 | 128 GB | 1 TB | $3,499 | |
| Bosgame M5 | 128 GB | 1 TB | $3,699 | |
| Minisforum MS-S1 MAX | 128 GB | 2 TB | $3,959 | |
| Beelink GTR9 Pro | 128 GB | 2 TB | $4,199 | |

Framework was out of stock as of a Nov 2026 report — check <https://frame.work>.

### The 64 vs 128 GB call — OPEN

Memory is soldered LPDDR5X on-package. **Not upgradeable. One shot.**

| Model | Q4 size | 64 GB | 128 GB |
|---|---|---|---|
| Qwen3-30B-A3B | ~18 GB | yes, 72–75 tok/s | yes |
| Qwen3-30B-A3B @ Q8 | ~32 GB | yes | yes |
| dense 70B | ~40 GB | yes, 12–15 tok/s | yes |
| **gpt-oss-120B** | ~60–65 GB | no headroom | yes, 31–34 tok/s |
| **Qwen3.5-122B-A10B** | ~70 GB | no | yes, 18–24 tok/s |

Those figures are community-measured on Framework Desktop / mini PCs (llm-tracker,
Level1Techs), i.e. the same class of box — not discounted laptop numbers.

- **64 GB ($1,959)** covers the stated workload completely. Qwen3-30B-A3B at ~72 tok/s
  is past the quality threshold for vault automation and faster than reading speed.
- **128 GB ($3,449)** is the only route to the 120B class, ever.

Decide deliberately: at a $1,490 delta this should be a goal being exercised, not a
hedge. If vault automation is the real use and 120B is aspirational, take 64 GB —
the difference buys a lot of API calls for the rare frontier query.

Note dense 70B is still only 12–15 tok/s even at 256 GB/s. The MoE lesson from
section 1 doesn't go away; it moves up a weight class. "Top-tier open-weight" in
practice means large sparse MoEs.

## 4. Architecture

```
            Tailnet (100.x.x.x) — fr3d's devices only
            +--------------------------------------+
  thoth ----|                                      |---- phone / iPad
 (laptop)   |   ptah  100.x.x.x:8080               |
            |   +-- llama-server (Vulkan or ROCm)  |
            |   +-- nomic-embed-text (vault index) |
            |   +-- whisper-cpp (transcription)    |
            +--------------------------------------+
                 bound 0.0.0.0, firewall: tailscale0 only
                 no port reaches the LAN or the internet
```

Host name **`ptah`** — creator/craftsman, fits the deity scheme (thoth, horus).

Verified 2026-12-17: `gfx1151` (Strix Halo) is in nixpkgs ROCm **7.2.3** default
`gpuTargets`, so this works from the channel already pinned in `flake.nix`. No
`HSA_OVERRIDE_GFX_VERSION` needed.

## 5. Module plan

### `modules/nixos/tailscale.nix` — new, shared

Currently inline in `hosts/thoth/default.nix`. Two hosts need it, so by repo
convention it moves to `modules/`.

```nix
{ pkgs-unstable, ... }:
{
  services.tailscale = {
    enable = true;
    # Stable 26.05 is stuck on 1.98; this drives tailscaled and the CLI.
    package = pkgs-unstable.tailscale;
    useRoutingFeatures = "client";
  };
}
```

Then delete the three `services.tailscale.*` lines from `hosts/thoth/default.nix`
and import the module there.

### `modules/nixos/hardware-amd-apu.nix` — new, ptah-only

```nix
{ pkgs, ... }:
{
  boot.kernelParams = [
    # GPU compute pool is GTT on Linux, not VRAM — ceilings, not reservations.
    "amdgpu.gttsize=117760"      # ~115 GiB; use 57344 on a 64 GB box
    "ttm.pages_limit=31457280"   # gttsize in 4 KiB pages
  ];

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [ rocmPackages.clr.icd ];
  };

  systemd.tmpfiles.rules = [
    "L+ /opt/rocm - - - - ${pkgs.rocmPackages.clr}"
  ];
}
```

### `modules/nixos/inference.nix` — new, ptah-only

`services.llama-cpp` exists in 26.05 with `host`/`port`/`model`/`modelsDir`/
`modelsPreset`/`extraFlags`/`openFirewall`.

```nix
{ pkgs, ... }:
let
  llama = pkgs.llama-cpp.override { vulkanSupport = true; };
in
{
  services.llama-cpp = {
    enable = true;
    package = llama;
    host = "0.0.0.0";              # firewall, not bind address, does the scoping
    port = 8080;
    openFirewall = false;          # never open to the LAN
    modelsDir = "/var/lib/llama-cpp/models";
    extraFlags = [ "--mmp" "0" "--ctx-size" "16384" ];
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 8080 ];
}
```

Vulkan over ROCm deliberately: single-source reports of a ~73% rocWMMA regression on
ROCm 7.2 (the version in nixpkgs), and Vulkan is the more reliable gfx1151 backend
today. Benchmark both, keep the winner. `--mmp 0` is a Strix-Halo-specific
recommendation from setup guides.

llama.cpp over Ollama: Ollama has historically underused GTT/unified memory on these
APUs, which is exactly the thing being paid for. (Note `services.ollama` *does* still
expose `acceleration` in 26.05, contrary to the comment in the retired
`modules/nixos/ollama.nix` — immaterial here, but that comment is wrong.)

### `hosts/ptah/default.nix` — new

```nix
{ inputs, outputs, pkgs-unstable, ... }:
{
  imports = [
    ./hardware-configuration.nix

    ../../modules/nixos/nix-settings.nix
    ../../modules/nixos/hardware-amd-apu.nix
    ../../modules/nixos/networking.nix
    ../../modules/nixos/security.nix
    ../../modules/nixos/tailscale.nix
    ../../modules/nixos/inference.nix

    inputs.sops-nix.nixosModules.sops
  ];

  networking.hostName = "ptah";

  services.openssh.enable = true;
  services.tailscale.extraUpFlags = [ "--ssh" ];

  # Headless box — stay reachable.
  systemd.sleep.extraConfig = "AllowSuspend=no";

  system.stateVersion = "26.05";
}
```

No desktop, audio, lab, or smartcard modules — the point of the host split.

### `flake.nix` — add alongside `thoth`

```nix
nixosConfigurations.ptah = nixpkgs.lib.nixosSystem {
  inherit system;
  specialArgs = { inherit inputs outputs pkgs-unstable; };
  modules = [ ./hosts/ptah ];
};
```

## 6. The BIOS gotcha

**Set the UMA framebuffer to 512 MB, not 96 GB.** The large-carveout advice all over
the internet is a *Windows* constraint. On Linux the compute pool is GTT, and a big
carveout just steals memory from the OS. This is the most common misconfiguration of
these boxes.

## 7. Keeping it to fr3d's devices

- Firewall exposes 8080 **only on `tailscale0`**. Nothing binds to the LAN; no port
  forward; unreachable from the internet by construction.
- **Tailscale ACLs** in the admin console — restrict `ptah:8080` to own device tags.
  This is what actually enforces the boundary if a node is ever shared.
- **`services.tailscale.authKeyFile`** pointed at a SOPS secret so ptah rejoins the
  tailnet unattended after a rebuild. Secret lands at `/run/secrets/` via activation,
  not a systemd unit.

## 8. Implementation order

1. Buy; install stock NixOS; confirm `tailscale status` from thoth.
2. BIOS: UMA framebuffer -> 512 MB.
3. Land the four modules; `nixos-rebuild build --flake .#ptah` **from thoth** before
   switching on the box.
4. Verify GTT: `cat /sys/class/drm/card0/device/mem_info_gtt_total` -> ~115 GB.
5. Benchmark Vulkan vs ROCm on Qwen3-30B-A3B; keep the faster.
6. Wire the vault work — embeddings index, then the Whisper path.

## 9. Vault-side work (independent of hardware)

From the thoth evaluation, ranked by value per effort. The first two run fine on
thoth *today* and don't need ptah at all:

1. **Embeddings over the vault** — `nomic-embed-text` (~274M) indexes 219 notes /
   ~80K words in seconds. Semantic search and "related notes". Highest payoff.
   At this corpus size use `sqlite-vec` plus a script; Chroma/Qdrant is
   infrastructure for a problem the vault doesn't have.
2. **Local Whisper** — `whisper-cpp` 1.8.4 is in nixpkgs; small/medium runs faster
   than realtime on AVX-512. Wispr Flow is already bound to `$mod+Shift+d`
   (`modules/home-manager/desktop.nix:110`) but is cloud; this adds a private path.
3. **Small-model mechanical passes** — titles, tags, frontmatter, link candidates,
   first-pass `inbox/` summaries. 3–4B is sufficient.
4. **Research synthesis** — keep on Claude. Prefill cost plus the quality gap make
   this the weakest local use even on ptah.

Honest framing: the existing Claude Code skill set (`distill`, `monthly`, `quarterly`,
`vault-review`, `publish`) already does synthesis better than any local model will.
Local inference buys **privacy, offline capability, zero marginal cost on
high-volume mechanical passes, and always-on background jobs** — not better notes.

## 10. Open decisions

- [ ] 64 GB vs 128 GB (section 3) — the one real decision
- [ ] Framework DIY vs a turnkey box (SSD cost, stock, warranty)
- [ ] Buy now, or wait for Gorgon Halo (up to 192 GB, 2026–27) / Medusa Halo
      (LPDDR6, late 2027). Current prices are DRAM-shortage inflated. The 395 is
      mature on Linux today; waiting is defensible if not in a hurry.
- [ ] If ptah is deferred: is thoth's DIMM A socketed (section 1)?
- [ ] Add `zramSwap.enable = true` on thoth regardless — it has no swap, and an OOM
      mid-inference takes down whatever else is open.

## Sources

Hardware prices and status, read 2026-12-17:

- Strix Halo price tracker — <https://openclawdc.com/gear/strix-halo/>
- 64 vs 128 GB pricing — <https://storagediskprices.com/ryzen-ai-max-395-mini-pc/>
- Every Strix Halo mini PC 2026 — <https://nasnerd.com/every-strix-halo-mini-pc-ai-box-2026-complete-guide/>
- AI Max+ 395 benchmarks — <https://www.llamabuilds.ai/gpus/ryzen-ai-max-plus-395>
- GTT / BIOS setup — <https://github.com/Gygeek/Framework-strix-halo-llm-setup>
- Tuned llama.cpp for gfx1151 — <https://github.com/Nathanw1014/strix-halo-llamacpp>
- Phoronix, ZBook Ultra G1a end-of-2026 — <https://www.phoronix.com/review/hp-zbook-ultra-g1a-2026>
- Asahi M3/M4/M5 bring-up — <https://www.phoronix.com/news/Asahi-Linux-EOY-2025-CCC>
- Asahi Progress Report 7.2 — <https://asahilinux.org/2026/08/progress-report-7-2/>
