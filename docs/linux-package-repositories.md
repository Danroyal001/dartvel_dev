# Linux package repositories

The Dartvel CLI is published as a signed package repository for each of the four
Linux package managers, as direct downloads with a one-line installer, and as a
Flatpak repository, in addition to Homebrew, npm, pub.dev and GitHub releases. Every repository is a directory of static files served by this
project's nginx; there is no server program behind any of them.

| Repository | Address | Package manager | Packages | Index signed with |
|---|---|---|---|---|
| apt | https://apt.dartvel.dev | Debian, Ubuntu and derivatives | `.deb` (amd64, arm64) | OpenPGP key (below) |
| dnf / yum / zypper | https://rpm.dartvel.dev | Fedora, RHEL and clones, Amazon Linux 2023, openSUSE | `.rpm` (x86_64, aarch64) | the same OpenPGP key |
| pacman | https://arch.dartvel.dev | Arch Linux, Arch Linux ARM | `.pkg.tar.zst` (x86_64, aarch64) | the same OpenPGP key |
| apk | https://apk.dartvel.dev | Alpine | `.apk` (x86_64, aarch64) | an RSA key of its own (apk cannot use OpenPGP) |
| downloads | https://dl.dartvel.dev | any Linux (`curl \| sh`), Nix, AppImage | `.tar.gz`, `.AppImage`, Nix payloads | `SHA256SUMS.asc`, signed with the OpenPGP key |
| flatpak | https://flatpak.dartvel.dev | Flatpak | signed ostree repository | the OpenPGP key (ostree summary signature) |

These are Dartvel's own repositories. The package is not in the Debian, Ubuntu,
Fedora, Arch or Alpine archives: the licence is the Functional Source License,
which those archives do not accept, and the Dart SDK is not packaged by them.

## The signing keys

One OpenPGP key signs the apt, dnf and pacman repositories:

- Fingerprint `90E5 4154 9E54 A48B 5834  D976 C249 694E 4FAB D2A8`
  (`C249694E4FABD2A8`), RSA 4096, created 2026-12-10, **expires 2031-12-09**.
  RSA, not Ed25519, so that older apt and rpm releases verify it.
- The secret key is in `~/.config/dartvel-apt/gnupg` on the server (mode 700).
  Its passphrase is `DARTVEL_APT_GPG_PASSPHRASE` in `~/.config/agent-secrets.env`
  (mode 600) and nowhere else: not in git, not on a command line (the tools feed
  it to gpg on standard input).
- The revocation certificate is `~/.config/dartvel-apt/gnupg/openpgp-revocs.d/90E541549E54A48B5834D976C249694E4FABD2A8.rev`.
  Publishing it (and re-issuing `dartvel.gpg` without the key) revokes the key.
- The public key is served as `https://apt.dartvel.dev/dartvel.gpg` (binary, for
  `/usr/share/keyrings`), `https://apt.dartvel.dev/dartvel.asc` (armored),
  `https://rpm.dartvel.dev/dartvel.asc` and `https://arch.dartvel.dev/dartvel.asc`.

The apk repository has its own key pair, `dartvel@apk.dartvel.dev-058bae61.rsa`
(private, no passphrase, mode 600) and `.rsa.pub` in `~/.config/dartvel-apk`.
The public half is served at `https://apk.dartvel.dev/keys/`.

Neither secret key is backed up off the server. Losing the server without a copy
means issuing new keys and asking every user to import them; copy
`~/.config/dartvel-apt/` and `~/.config/dartvel-apk/` somewhere encrypted that
is not this server.

### Renewing before the key expires

Clients keep the key they downloaded when they set the repository up, with its
expiry inside it. An expired key makes `apt update` fail for everyone, so renew
long before 2031-12-09 (a year ahead is safe):

1. `gpg --homedir ~/.config/dartvel-apt/gnupg --quick-set-expire <fingerprint> 5y`
   extends the same key, so the fingerprint and every signature stay valid.
2. Publish a release (or re-run the tools with the current packages) so the
   served `dartvel.gpg` and `dartvel.asc` carry the new expiry.
3. Tell users to download the key again (the install commands below do that).
   A keyring package that updates the key through apt itself is not built yet.

Replacing the key altogether (compromise, or the passphrase leaked) is a
different event: generate a new key, publish both keys in `dartvel.gpg` for one
release so existing installs can verify the transition, then drop the old one.

## Installing

### Debian and Ubuntu (apt)

```sh
sudo install -d -m 0755 /usr/share/keyrings
curl -fsSL https://apt.dartvel.dev/dartvel.gpg | sudo tee /usr/share/keyrings/dartvel.gpg >/dev/null

sudo tee /etc/apt/sources.list.d/dartvel.sources >/dev/null <<'EOF'
Types: deb
URIs: https://apt.dartvel.dev
Suites: stable
Components: main
Architectures: amd64 arm64
Signed-By: /usr/share/keyrings/dartvel.gpg
EOF

sudo apt update
sudo apt install dartvel
```

The repository's own copy of that sources file is
`https://apt.dartvel.dev/dartvel.sources`. The key is pinned with `Signed-By`;
`apt-key` is never used. Needs `curl` and `ca-certificates` (`sudo apt install
curl ca-certificates` on a minimal image). The package needs glibc 2.34 or newer
(Debian 12, Ubuntu 22.04 and later); older releases refuse it with a clear
dependency error.

### Fedora, RHEL, Rocky, Alma, Amazon Linux 2023 (dnf, yum)

```sh
sudo curl -fsSL https://rpm.dartvel.dev/dartvel.repo -o /etc/yum.repos.d/dartvel.repo
sudo dnf install dartvel
```

`dartvel.repo` is:

```ini
[dartvel]
name=Dartvel
baseurl=https://rpm.dartvel.dev/$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://rpm.dartvel.dev/dartvel.asc
```

Both the packages (`gpgcheck`) and the repository metadata (`repo_gpgcheck`)
are checked against the key; dnf asks to import it on the first install.

### openSUSE (zypper)

```sh
sudo rpm --import https://rpm.dartvel.dev/dartvel.asc
sudo zypper addrepo https://rpm.dartvel.dev/dartvel.repo
sudo zypper install dartvel
```

### Arch Linux (pacman)

```sh
curl -fsSL https://arch.dartvel.dev/dartvel.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key 90E541549E54A48B5834D976C249694E4FABD2A8
curl -fsSL https://arch.dartvel.dev/dartvel.conf | sudo tee -a /etc/pacman.conf >/dev/null
sudo pacman -Sy dartvel
```

`dartvel.conf` is the block `[dartvel]`, `SigLevel = Required DatabaseRequired`,
`Server = https://arch.dartvel.dev/$arch`. Packages and the database are both
signed and both required.

### Any Linux (one-line installer)

```sh
curl -fsSL https://dl.dartvel.dev/install.sh | sh
```

The installer is `tool/linux-packages/install.sh`, copied to the site on every
release. It downloads the tarball, `SHA256SUMS` and `SHA256SUMS.asc` from
`https://dl.dartvel.dev/releases/v<version>/`, checks the signature against the
fingerprint it carries, then the digest. Options and what it needs are in
`docs/packaging/tarball.md`. `https://dl.dartvel.dev/latest` is the newest
version on one line; it only ever moves forward.

### Flatpak

The Dartvel CLI is published as the Flatpak `dev.dartvel.Dartvel` (x86_64 only for now), signed with the same OpenPGP key. It runs on the
freedesktop runtime (`org.freedesktop.Platform//25.08`), which comes from Flathub, so Flathub
must be set up as a remote (it is on most distributions that ship Flatpak). The Flatpak has
the network and the home folder, nothing else.

```sh
flatpak remote-add --if-not-exists dartvel https://flatpak.dartvel.dev/dartvel.flatpakrepo
flatpak install dartvel dev.dartvel.Dartvel
flatpak run dev.dartvel.Dartvel --version
```

`dartvel.flatpakrepo` carries the public key. The repository itself is
`https://flatpak.dartvel.dev/repo/`. It is built by `tool/linux-packages/build_flatpak.sh`
(flatpak-builder in a throwaway Fedora container; the server itself has no Flatpak) and
published by `tool/publish_linux_packages.sh`. See `docs/packaging/flatpak.md`.

### Snap

A classic snap is built (`dartvel build linux --format snap`, and
`tool/ci/package_cli.dart` for the CLI) and installs with
`sudo snap install --dangerous --classic dartvel_<version>_amd64.snap`. It is
not in the Snap Store yet: the upload needs the owner's Snap Store login and a
classic-confinement approval (docs/packaging/snap.md, docs/releasing.md).

### Alpine (apk)

```sh
wget -O /etc/apk/keys/dartvel@apk.dartvel.dev-058bae61.rsa.pub \
  https://apk.dartvel.dev/keys/dartvel@apk.dartvel.dev-058bae61.rsa.pub
echo https://apk.dartvel.dev/v3/main >> /etc/apk/repositories
apk update
apk add dartvel
```

Alpine uses musl and the Dartvel CLI release binary is built against glibc
(2.34 or newer). The package depends on `gcompat` and `libgcc`, which `apk add`
brings in, and `dartvel --version` runs on Alpine 3.21 that way. `gcompat` is a
compatibility layer, not glibc: nothing beyond `--version`, `--help`, `doctor`
and `update --check` has been run on musl. Building an app on Alpine needs a
musl Flutter, which is not something Dartvel provides.

## Publishing a release

On the server that holds the keys, with the packages built by
`dartvel build linux --format deb|rpm|pacman|apk` for both architectures in
`dist/packages/{deb,rpm,pacman,apk}/`, plus `dl/` (tarballs, AppImages, Nix payloads) and
`flatpak/` (`repo/` and `dartvel.flatpakrepo`) for the download site and the Flatpak
repository:

```sh
tool/publish_linux_packages.sh v3.50.4 dist/packages
```

It runs the tools in order (apt, rpm, arch, apk, dl, flatpak), or a subset with
`--only apt,rpm`. The download site (`tool/ci/dl_repository.dart`) writes `SHA256SUMS`
for the release, signs it (`SHA256SUMS.asc`), copies `install.sh` and the key,
and writes `/latest` last, and only ever forward. Each tool:

1. builds the new state in `/srv/<host>/staging.<pid>`, beside the live
   repository, carrying the existing packages over as hard links (no package
   bytes are copied, and old versions stay downloadable);
2. adds and signs the new packages, rebuilds the indexes from everything in the
   pool, keeps the newest 10 versions per architecture (`--keep`);
3. verifies the staged state the way the client would: signatures against the
   served public key in a keyring that holds nothing else, every index against
   its digests, every package against the index (and, for rpm, `rpm --checksig`
   in a container that imported only the served key);
4. only then swaps it in: the repository directory `/srv/<host>/current` is a
   symlink to `releases/<stamp>`, replaced with one rename. The state it
   replaces stays as `previous` for one more run.

A run that fails at any step discards its staging directory; the live
repository is untouched. The four repositories are independent: when the third
fails, the first two are already published, and the script says so.
`tool/publish_linux_packages.sh --verify-only` re-checks what is live.

`rpm` and `createrepo_c` (dnf), `repo-add` (pacman) and `apk`/`abuild-sign` are
not installed on the server and must not be: the tools run them in throwaway
containers (`fedora:latest`, `archlinux:latest`, `alpine:latest`), handing them
only what they need as mounts. The OpenPGP key ring is copied into a temporary
directory for the rpm run and deleted (the passphrase file is shredded)
afterwards.

## Hosting

- Files: `/srv/{apt,rpm,arch,apk,dl,flatpak}.dartvel.dev/`, owned by `sigmadev`.
- nginx: `/etc/nginx/sites-enabled/{apt,rpm,arch,apk,dl,flatpak}.dartvel.dev.conf`; copies
  in `tool/linux-packages/nginx/`. Indexes and keys are cached for no longer than
  a minute (or revalidated), packages and content-addressed metadata for a year
  (`immutable`). `/` redirects to https://dartvel.dev/docs.
- DNS: A and AAAA records for the six names in the Cloudflare zone for
  `dartvel.dev`, proxied. The origin certificates are Let's Encrypt
  certificates issued with certbot's webroot method (`/var/www/_acme`) and renewed
  by the server's usual certbot timer.

## Recovery

- A bad release is replaced by publishing the fixed one (always roll forward).
  If the owner asks for a rollback of one repository, point `current` back at the
  state `previous` names:
  `cd /srv/<host> && ln -s "$(readlink previous)" current.tmp && mv -T current.tmp current`.
  Only the current and previous states exist.
- The staging directories `/srv/<host>/staging.<pid>` left by a crashed run are
  safe to delete; the next run clears one of the same name itself.
- If nginx or DNS is lost, the vhost files and the record list above recreate
  them; the repository content is rebuilt by re-running the publish script with
  the packages of every release you want kept (older packages are only kept in
  `/srv/<host>/current` and `previous`; keep the release assets on GitHub).

## What is verified

All on 2026-12-10, amd64, with the real 3.50.4 CLI binary. "Staging" means a
repository built by the tool in a throwaway directory and served over plain HTTP
by a throwaway container, so that two versions could be published in turn and
tampered copies served. "Public" means the live repository over HTTPS through
Cloudflare, from a clean container.

| Repository | Clean container | Install | Upgrade | Remove | Tampering refused |
|---|---|---|---|---|---|
| apt | Debian 13, Ubuntu 24.04 | staging and public | staging | staging | `Packages` edited after signing; `InRelease` edited |
| dnf | Fedora 45, Amazon Linux 2023 | staging and public, both | staging, both | staging and public, both | package edited (gpgcheck); `repomd.xml` edited (repo_gpgcheck) |
| pacman | Arch Linux | staging and public | staging (3.50.3 from the pool, then to 3.50.4) | staging | package edited (checksum) |
| apk | Alpine 3.21 | staging and public; refused without the key | staging | staging | package edited; index edited |
| dl | Debian 13 | public (`curl \| sh`, signature and digest checked) | not applicable | `uninstall.sh` not run | not run |

Details worth knowing:

- Every install fetched the key from the repository itself, used `Signed-By`
  (apt), `gpgcheck=1` and `repo_gpgcheck=1` (dnf), `SigLevel = Required
  DatabaseRequired` (pacman) or the key in `/etc/apk/keys` (apk), and ran
  `dartvel --version`, which printed the CLI banner.
- The first rpm of 3.50.4 could not be installed: it owned `/usr/bin`, which
  Fedora's `filesystem` package owns with a different mode. The repository
  tests found it; the writer was fixed (it no longer owns system directories)
  and the rebuilt package installs and upgrades on both Fedora and Amazon
  Linux, where it also pulls in `tar` and `gzip`, which the launcher needs.
- On Alpine the glibc release binary runs through `gcompat` (the package
  depends on it, so `apk add dartvel` brings it in): `dartvel --version`
  printed the banner. Nothing beyond `--version` was run on musl.
- `repo-add` keeps one entry per package in the pacman database, so the
  newest version is what `pacman -S` installs; older files stay in the
  directory and can be installed with `pacman -U <url>`.

Not verified:

- arm64 / aarch64 (3.50.6, the first release with a real arm64 binary): the release asset runs
  (checked under qemu in a Debian arm64 container, `--version`), and the `.deb`, `.rpm`, `.apk`
  and pacman packages for it are published; the rpm and apk signatures verify, but no package was
  installed and run on arm64 hardware or under emulation, and the Flatpak is x86_64 only.
- zypper (openSUSE) and yum on RHEL 7 or older; the `.repo` file is standard but
  neither was run.
- Flatpak: installed and run from the live remote in a Fedora container (root and an ordinary
  user) on 2026-12-11; GNOME-runtime graphical applications and aarch64 were not built.
- `uninstall.sh` and `--version`/`--system` variants of `install.sh` against the
  live site; they were checked against a local server (`docs/packaging/tarball.md`).
- The behaviour of apk-tools 3 (Alpine 3.22 and later) with the index, which
  `alpine:3.21`'s apk-tools 2 writes. apk 3 reads that format.
