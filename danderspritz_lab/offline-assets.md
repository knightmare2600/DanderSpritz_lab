# Offline assets — files to vendor into the repo

The build pulls a number of things off the internet. Most go through Chocolatey
(a package *feed*, not a single file — see the bottom of this page), but a
handful are **direct downloads of specific files** from third-party mirrors that
rot. Those are the ones worth committing to the repo so the lab builds without
depending on a URL staying alive.

> **Not verified from here:** I have not been able to test which of these URLs
> are still live (the build host that produced this note has no outbound
> access). Risk levels below are judgement from the source, not confirmed
> reachability. Treat "HIGH" as "assume it's gone, vendor it".

## How vendored files are delivered — the per-VM media CD

Vendored installers live in the repo's top-level **`tools/`** directory. At build
time, `roles/proxmox_vm` builds **one per-VM "media" ISO** that carries both the
rendered `Autounattend.xml` (at its root, which Windows Setup auto-scans for) and
the files mapped for that VM, uploads it to Proxmox storage, and attaches it as a
single CD on **ide0** (any VM with `tools_iso: true` gets the installers folded
in; all three currently do). This replaced the old split of a separate
`<vm>-unattend.iso` and `<vm>-tools.iso` — one disc instead of two, freeing an
IDE slot. During configuration the guest copies the installers off that CD to
where each `Install-*.ps1` expects them; the scripts use the local copy if
present and **fall back to downloading** if not — so the lab builds both offline
and online. This avoids dragging the files over WinRM (slow) and is how larger
additions (e.g. SP1) are delivered too. The preflight SHA-256s everything in
`tools/` against the mapping before a build starts.

> Because the answer file now rides on the media ISO (which is skip-if-present),
> editing an answer file or the staged tools means an on-node copy is **stale**:
> delete it to force a rebuild, e.g. `pvesm free local:iso/<vm>-media.iso` (or via
> the PVE web UI), then re-run the build.

> virtio drivers and the qemu guest agent are **not** vendored here — they come
> from the `virtio-win.iso` attached at build time (drivers in the windowsPE
> pass, agent installed by `common_windows`). No need to add them to `tools/`.

## DanderSpritz box (Windows 10) — ✅ vendored & wired

In `tools/`, delivered via the tools CD, SHA-256 pinned in `danderspritz_tools`:

| Filename | What it is | Original source | Risk if not vendored |
|----------|-----------|----------------|------|
| `jre-6u21-windows-i586.exe` | Java 6u21 — the DanderSpritz/FuzzBunch GUI needs **Java 6** specifically | `ww2.chemistry.gatech.edu/software/JRE/...` (a university mirror) | **HIGH** |
| `pywin32-221.win32-py2.6.exe` | pywin32 build 221 for **32-bit** Python 2.6 (must be `win32`, not `win-amd64`) | SourceForge (`jaist.dl.sourceforge.net`) | **HIGH** |
| `python-2.6.6.msi` | Python 2.6.6 (32-bit) | `github.com/numpy/numpy-vendor/raw/master/...` | MEDIUM |

Downloaded at build time and baked onto the tools CD (not in the repo — ~200 MB):

| Item | What it is | Source | Handling |
|------|-----------|--------|----------|
| `EQGRP_Lost_in_Translation` | **DanderSpritz + FuzzBunch themselves** — extracted to `C:\Users\vagrant\eqtools` | `codeload.github.com/x0rz/EQGRP_Lost_in_Translation/zip/refs/heads/master` (`eqgrp_url`) | `build.yml` downloads it once on the control node (cached in `eqgrp_cache_dir`), adds the zip to the tools CD, and the guest expands it — no git/internet needed on the guest. `Install-DanderSpritz.ps1` falls back to `git clone` if the zip isn't staged. The upstream repo has been dormant ~9 years, so the master archive is effectively a fixed snapshot — pinning a commit in `eqgrp_url` is optional. Set `fetch_eqgrp: false` to skip and clone on the guest instead. |

## Target box (Windows 7) — SP1 on the tools CD

| Filename | What it is | Source | Decision |
|----------|-----------|--------|----------|
| `windows6.1-KB976932-X64.exe` | Windows 7 **SP1** (~903 MB / 947,070,088 bytes; saved on the guest as `KB976932-X64.exe`; SHA-256 `f4d1d418…aa64c8`) | A dedicated **Internet Archive item** (`sp1_url`) whose archive-computed MD5+size match the published installer — **Microsoft removed the original** (do not use a Wayback `id_` capture; those truncate large files) | **Installed at configure time by the target role** (`win_get_url` from `sp1_url`, SHA-256-verified), which defaults to the archive (no web server). `prep.yml` also vendors it in `tools/`. NOT on the CD by default — SP1 would make a ~1 GB tools ISO needing ~2 GB in `proxmox_vm_build_dir` (default `/tmp`), which overflows; set `fetch_sp1: true` + a roomy `proxmox_vm_build_dir` to bake it on. `Install-SP1.ps1` only runs the staged, verified file. |

### Post-SP1 servicing KBs (Win7 target) — on the media CD, installed by the bootstrap

`KB2999226` (Universal CRT — a `vcredist2015` prerequisite), `KB3033929` (SHA-2
code signing) and `KB3035131`, as the **Windows6.1 x64** `.msu` files, are
vendored (via `prep.yml`, from `target_kb_tools` in `group_vars/all.yml`) and
baked onto the target's media CD. `bootstrap-ps5.cmd` installs them with `wusa`
at **first logon** (steps 4–6, after SP1/.NET/WMF). They are **not** installed
over WinRM: `wusa` returns "access denied" (exit 5) when a WinRM session is its
ancestor — Microsoft does not support Windows Update over WinRM, and choco's
`windowsupdate` packages (which call `wusa` internally) fail the same way. The
DC's CD carries none of these, so the bootstrap skips them there.

## PowerShell 5.1 bootstrap — cold 2008 R2 (DC) and Win7 (target)

These boxes ship **PowerShell 2.0**; modern `ansible.windows` modules require
**5.1**, and a cold PS 2.0 box can't TLS-download installers. So both are
vendored in `tools/` and installed **at first logon** from each box's tools CD
(answer-file orders 25–27), before Ansible connects. Both are gitignored (large).

| Filename | What it is | Source | Decision |
|----------|-----------|--------|----------|
| `NDP452-KB2901907-x86-x64-AllOS-ENU.exe` | .NET Framework **4.5.2** (~69 MB; SHA-256 `6c2c5891…a86f3781`) — WMF 5.1 prerequisite | Microsoft Download Center (id=42642) / web archive | Vendored on the DC+target CD; installed `/q /norestart` at first logon. SHA-256 verified by preflight. |
| `Win7AndW2K8R2-KB3191566-x64.msu` | **WMF 5.1 / PowerShell 5.1** (~80 MB) — extract from `...-x64.zip` | Microsoft Download Center (id=54616) / Legacy Update | Vendored on the DC+target CD; installed `wusa /quiet /norestart`, then a reboot activates PS 5.1. Set `sha256` in `windows_bootstrap_tools` to enforce verification. |

## Domain controller (Server 2008 R2)

| Filename | What it is | Current source | Risk |
|----------|-----------|----------------|------|
| `windows-event-forwarding-master.zip` | Palantir WEF subscriptions/configs | `github.com/palantir/windows-event-forwarding/archive/master.zip` | MEDIUM |

## Not single files — feeds (flagged, can't just "drop in a file")

- **Chocolatey** (`chocolatey.org/install.ps1` + the community feed) provides:
  `git.install`, `powershell`, `dotnet4.5`, the Win7 KB packages
  (`KB2454826`, `KB2534366`, `KB2533552`, `KB3035131`, `KB3033929`, `KB2999226`),
  `vcredist2015`, `sysinternals`, `sysmon`. These generally still resolve.
  Risk: LOW–MEDIUM.
- **FLARE myget feed** (`myget.org/F/flare`) — **retired.** It served the old
  RE tools (`apimonitor`, `exeinfope`, `hxd`, `peid`, `peview`, `windbg`,
  `wireshark.flare`, `binaryninja`, `hashcalc`, `idafree70`, `ollydbg2`) and is
  now dead (every `FindPackagesById` returns an empty feed). The dozen
  `Install-FLARE*.ps1` / `Set-ChocolateyFLARERepo.ps1` choco scripts are gone.

## RE / analysis toolset — direct downloads (not a feed)

The RE tools are now **direct downloads** listed in `flare_tools`
(`group_vars/all.yml`), fetched at configure time by
`roles/common_windows/tasks/install_flare_tools.yml` into the user's
`Desktop\tools` folder — not vendored (Ghidra / Binary Ninja are hundreds of MB)
and not on the tools CD. All best-effort: not part of the exploit chain, so a
dead URL or a non-silent installer (timeout-guarded) never aborts a build.

- **On the Win7 target** (`target_install_flare`, default `true`): only the
  Win7-capable subset — **x64dbg, HxD, ExeInfoPE, HashCalc, API Monitor**.
- **On the Win10 DanderSpritz box** (`danderspritz_install_flare`, default
  `true`): **all** of them, including the ones that need newer than Win7 —
  **Wireshark 4.x** (dropped Win7 at 4.0), **Ghidra 12.2** (needs JDK 21, itself
  Win10+), **Binary Ninja** (Win10+).

URLs rot; update them in `flare_tools` as needed. Ghidra also needs a JDK 21 on
the box to actually launch (not installed by the playbook).

---

## Required ISOs (full filenames, for reference)

| Host | Full ISO filename |
|------|-------------------|
| DC (Server 2008 R2 SP1, x64) | `7601.17514.101119-1850_x64fre_server_eval_en-us-GRMSXEVAL_EN_DVD.iso` |
| Target (Windows 7 Enterprise RTM, x64) | `7600.16385.090713-1255_x64fre_enterprise_en-us_EVAL_Eval_Enterprise-GRMCENXEVAL_EN_DVD.iso` — SP1 is **installed as the first bootstrap step** from the tools CD (`fetch_sp1: true`), because WMF 5.1 / PowerShell 5.1 need SP1: bootstrap-ps5.cmd does SP1 → reboot → .NET/WMF → reboot. |
| DanderSpritz (Windows 10 Enterprise 2016 LTSB / 1607, x64, Eval) | `14393.0.160715-1616.RS1_RELEASE_CLIENTENTERPRISE_S_EVAL_X64FRE_EN-US.ISO` — 1607 LTSB (not 1507) because it is the first Win10 build with PowerShell 5.1 in-box (ansible-core needs 5.1; Win10 1507 is stuck at 5.0 with no WMF 5.1 available). EVAL media = keyless: the `w10` answer file carries no product key. |

These are **not** vendored into the repo (licensing + size); stage them into
Proxmox ISO storage as described in [`../proxmox.md`](../proxmox.md). Checksums
are in the top-level [`../README.md`](../README.md).
