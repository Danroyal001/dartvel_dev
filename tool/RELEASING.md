# Releasing Dartvel

This document defines the release process for Dartvel packages and the mandatory post-release fleet verification.

## Release Process

### 1. Pre-Release Verification
1. Ensure all tests across all packages pass (`dart test`, `flutter test`).
2. Run `dart analyze` across packages to ensure zero errors or unhandled warnings.
3. Verify version bumps across all packages:
   - `packages/dartvel_core`
   - `packages/dartvel_shelf`
   - `packages/dartvel_flutter`
   - `packages/dartvel_scene`
   - `packages/dartvel_generator`
   - `packages/dartvel_cli`
   - `packages/dartvel_dev`
   - Corresponding npm wrappers (`npm/dartvel_cli`, `npm/dartvel_dev`)
4. Verify `CHANGELOG.md` reflects all changes and fixes.
5. Run `tool/publish.sh --dry-run` to verify credentials, ordering, and package contents without publishing.

### 2. Publishing
Execute `tool/publish.sh` to publish in the strict dependency order:
```bash
tool/publish.sh
```
Packages are published in topological order:
`dartvel_core` -> `dartvel_shelf` -> `dartvel_flutter` -> `dartvel_scene` -> `dartvel_generator` -> `dartvel_cli` -> `dartvel_dev`, followed by npm packages.

---

## After Every Release Checklist

> **Standing Owner Rule**: All our apps and sites run the latest Dartvel. Each release ends with every app upgraded to the newly published version, rebuilt, diffed against live, and redeployed. We lead by example.

Immediately following any published release, complete every step in this checklist:

### 1. Upgrade Fleet Dependencies
Upgrade the Dartvel dependency constraints in every fleet app and site to the newly published version:
- [ ] **dartvel.dev + Studio** (`sites/dartvel_site`): bump constraints to `^{VERSION}`.
- [ ] **Wahala / NaijaLife** (`~/naijalife`): bump constraints to `^{VERSION}`.
- [ ] **EatingToday** (`~/eating-today`): bump constraints to `^{VERSION}`.
- [ ] **Elena** (`~/elena-assistant`): bump constraints to `^{VERSION}`.
- [ ] **Dartvel VPN** (`~/passepartout/app-dartvel`): bump constraints to `^{VERSION}`.
- [ ] **Authenticator** (`~/dartvel-authenticator`): bump constraints to `^{VERSION}`.
- [ ] **Job Portals** (`~/jobs-dv/daniel-jobs`, `nelson-jobs`, `precious-jobs`, `promise-jobs`): bump constraints to `^{VERSION}`.
- [ ] **Media-Bits** (`~/media-bits/app`): bump constraints to `^{VERSION}`.
- [ ] **Dartvel Cloud** (`~/wt/cloud-phase0/apps/cloud_dashboard`): bump constraints to `^{VERSION}`.

Run `flutter pub get` or `dart pub get` in each project to resolve to the new release.

### 2. Verify Fleet Compliance
Run `dartvel-fleet` to audit the entire fleet:
```bash
~/bin/dartvel-fleet
```
- [ ] Exit code must be `0` (clean pass across all apps).
- [ ] Verify that no app has outdated dependency constraints, stale locks, or unverified live binaries.

### 3. Rebuild Every App
Rebuild production binaries for every app using `~/heavy.sh`:
- [ ] Build web-server apps: `dartvel build web-server`
- [ ] Build desktop/mobile apps as applicable: Linux bundles, Android APK/AAB, Chrome extensions.
- [ ] Generate build manifests (`dartvel-build.json`) capturing the exact commit, package versions, and SHA256 binary hash.

### 4. Diff Against Live Deployments
Never ship a regression. Before deploying:
- [ ] Diff rendered routes against the live deployment (`curl` / HTML diff).
- [ ] Confirm identical DOM structure or intentional changes only (e.g. new doc sections, upgraded studio features).
- [ ] Verify no unexpected layout shifts, missing styles, or broken embedded assets.

### 5. Redeploy and Validate
- [ ] Redeploy web-server binaries to `/srv/<domain>/releases/` and update `current` symlinks.
- [ ] Restart corresponding systemd units (`dartvel-site.service`, `dartvel-authenticator.service`, etc.).
- [ ] Smoke check live HTTPS endpoints:
  - Check HTTP status codes (200 OK).
  - Verify server-rendered HTML is served from the first frame.
  - Verify Studio route (`/__studio`) and search API functionality.
- [ ] Run browser checks in headless Chrome:
  - Keyboard navigation (Tab order, Enter/Space activation).
  - Text selection and context menus.
  - Ctrl+F in-page search.
  - Screen reader accessibility labels.
  - Responsive layouts (mobile 360/390 px and desktop 1280/1440 px, light and dark themes).
