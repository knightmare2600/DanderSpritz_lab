# danderspritz_lab — Proxmox + Ansible edition

A port of the DanderSpritz lab from **Packer + Vagrant + VirtualBox** to
**Proxmox VE + Ansible**. Same three hosts, same `windomain.local` domain, same
intentionally-vulnerable Windows 7 target — but the images are installed
straight onto Proxmox from ISO and every box is configured over WinRM by
Ansible instead of Vagrant.

> **This lab is intentionally vulnerable** (unpatched SMBv1 on the target,
> default `vagrant:vagrant` creds, firewall off). Keep it on an **isolated**
> Proxmox bridge with no route to anything you care about.

## How this maps to the old pipeline

| Old | New |
|-----|-----|
| Packer unattended install from ISO | `build.yml` → `roles/proxmox_vm` (`community.general.proxmox_kvm` + a generated per-VM media ISO: answer file + vendored tools on one disc) |
| `Autounattend.xml` answer files | **Reused.** Rendered as templates with virtio `DriverPaths`, a proper WinRM 5985 firewall rule, and (static modes) a native `Microsoft-Windows-TCPIP` static IP keyed by MAC (`roles/proxmox_vm/templates/*.j2`, from `../answer_files/`) |
| Packer provisioners / Vagrant provisioners | `configure.yml` → `roles/{common_windows,domain_controller,target,danderspritz}`, which run the **existing** `../scripts/*.ps1` over WinRM |
| VirtualBox guest additions (`vm-guest-tools.bat`) | qemu-guest-agent (from the virtio-win ISO) |
| `vagrant-ssh.bat` / OpenSSH | dropped — Ansible connects over WinRM, which the answer files enable on first logon |

The `Vagrantfile`, `danderspritz_lab.json` and `vagrantfile-*.template` are not
used by this playbook.

## Prerequisites (one-time, manual — by design)

These are deliberately *not* automated: they are node-level and you only do them
once.

1. **Isolated bridge.** Create a Linux bridge on the Proxmox node for the lab
   net (default `vmbr40`, see `group_vars/all.yml`). Do **not** attach a
   physical NIC / uplink you care about.
2. **Pre-stage the ISOs** into the node's ISO storage (default `local`):
   - Windows Server 2008 R2 SP1 eval, Windows 7 Enterprise eval (RTM — SP1 is
     installed at first boot from the tools CD, see `group_vars/all.yml`), Win 10
     Enterprise 2016 LTSB (1607 Eval — the first Win10 with PowerShell 5.1, which
     `ansible-core` requires; Win10 1507 is capped at 5.0 and can't be managed)
     Enterprise eval (filenames in `lab_vms` in `group_vars/all.yml` — the same
     ISOs the old `danderspritz_lab.json` referenced).
   - `virtio-win.iso` (latest stable from the Fedora virtio-win project).
3. **Proxmox API token.** Datacenter → Permissions → API Tokens. Put the secret
   in `group_vars/vault.yml` (copy `vault.yml.example`, then
   `ansible-vault encrypt group_vars/vault.yml`).
4. On the control node:
   - `genisoimage` (for building the answer-file ISO).
   - The Ansible collections: `ansible-galaxy collection install -r requirements.yml`.
   - **pywinrm** — the python `winrm` module, needed by Ansible's WinRM
     connection to configure the guests: `sudo apt install python3-winrm`
     (Debian/Ubuntu) or `pip install pywinrm`.
   - **requests-ntlm** — needed for the NTLM transport (the default; see
     `group_vars/windows.yml`): `sudo apt install python3-requests-ntlm` or
     `pip install requests_ntlm`. `configure.yml` checks for both up front and
     fails with the install command if either is missing.

Set the real `proxmox_api_host`, `proxmox_node`, storage names and IPs in
`group_vars/all.yml`.

## Preflight asset prep (one-time)

The large vendored installers aren't in the repo. Fetch them all into `tools/`
once, from the known-good URLs, each SHA-256-verified:

```bash
ansible-playbook prep.yml
```

This pulls Windows 7 SP1 (from the Internet Archive — Microsoft removed it),
.NET 4.5.2, WMF 5.1 (PowerShell 5.1), and the SPICE guest tools (a qemu-ga that
runs on 2008 R2 / Win7). `jre-6u21`, `python-2.6.6` and `pywin32-221` are already
committed; the EQGRP/DanderSpritz zip is still fetched at build time. Re-running
is cheap — present, correctly-named files are left alone.

## Running

```bash
# everything: build the VMs, then configure them
ansible-playbook site.yml --ask-vault-pass

# just (re)build the VMs on Proxmox
ansible-playbook build.yml --ask-vault-pass

# just (re)configure already-built guests
ansible-playbook configure.yml --ask-vault-pass

# one host
ansible-playbook configure.yml --ask-vault-pass --limit target
```

Build is idempotent: a VM whose `vmid` already exists is left alone. To rebuild,
destroy it in Proxmox first.

`build.yml` runs a **preflight** first (`roles/preflight`): it checks via the
Proxmox API that each required ISO is present with the exact name (catching
case/spelling slips) and, when run on the PVE node, SHA-256s them against
`lab_vms[].iso_sha256`. Disable the hashing with `-e preflight_verify_sha256=false`.

**Build a subset** with `lab_vm_filter` (default `all`) — a comma-separated list
of `lab_vms` names, no file editing:

```bash
ansible-playbook build.yml -e lab_vm_filter=danderspritz --ask-vault-pass   # one box
ansible-playbook build.yml -e lab_vm_filter=dc,target     --ask-vault-pass   # a couple
```

An unknown name fails the run early with the list of valid names.

## Known rough edges (read before first run)

These are the parts that genuinely differ from VirtualBox and are most likely to
need a tweak for your node — none are hand-waved:

- **virtio driver drive letter.** `virtio_winpe_drives` (default `C:`–`H:`) in
  `roles/proxmox_vm/defaults/main.yml` are the letters the answer file offers the
  virtio CD at during install; whichever one it actually is gets the driver.
  If Setup still can't see the disk, boot the installer, press `Shift+F10`, check
  the CD letter, and widen the list. Alternative: use SATA for
  the disk and skip injection.
- **Post-promotion DC credentials.** After `dcpromo`, `vagrant` becomes a domain
  account. The default NTLM transport authenticates domain accounts, so set
  `ansible_user: "windomain\\vagrant"` (see `inventory/host_vars/dc.yml`) if a
  post-promotion task is rejected. (Basic auth cannot do this — another reason
  NTLM is the default.)
- **ISO / tool URL rot.** Several `../scripts/*.ps1` download tools from the
  internet (DanderSpritz, JRE 6u21, WinPython, FLARE packages). Those URLs were
  already fragile in the original project; this port does not fix them. The lab
  net therefore needs *outbound* internet during the build (via the gateway at
  `lab_gateway`), even though it must stay inbound-isolated.
- **Media ISO upload** uses the Proxmox API multipart upload, which reads the
  ISO into memory. The DC/DanderSpritz media ISOs (~150–200 MB) upload fine; the
  **target's ~1 GB** media ISO (it carries SP1) can be too big for the in-memory
  upload, so `scp tools/.build/target-media.iso` into the node's ISO dir (e.g.
  `/var/lib/vz/template/iso/`) and re-run — the build skips the upload when the
  ISO is already present. Because the answer file rides on this ISO (skip-if-
  present), editing an answer file or the tools means you must delete the on-node
  copy first (`pvesm free local:iso/<vm>-media.iso`) to force a fresh build.

## Lab facts

- Domain: `windomain.local` — DC `192.168.40.2`, Target `192.168.40.3`,
  DanderSpritz `192.168.40.4`
- Admin (all boxes): `vagrant` / `vagrant`

The usage walkthrough (FuzzBunch project, EternalBlue, DoublePulsar, PeddleCheap)
is unchanged — see the top-level `../README.md`.
