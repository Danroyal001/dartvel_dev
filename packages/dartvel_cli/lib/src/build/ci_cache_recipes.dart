# CI Cache Recipes (Track B.1)

These recipes are written by `dartvel create` so new projects have caching
by default.

## GitHub Actions

```yaml
- name: Restore build cache
  uses: actions/cache@v4
  with:
    path: .dartvel/cache
    key: ${{ runner.os }}-${{ matrix.platform }}-${{ hashFiles('pubspec.yaml', 'lib/**/*.dart') }}
    restore-keys: |
      ${{ runner.os }}-${{ matrix.platform }}-
```

## GitLab CI

```yaml
build:
  cache:
    paths:
      - .dartvel/cache/
    key: "${CI_RUNNER_EXECUTABLE_ARCH}-${CI_JOB_NAME}-${CI_COMMIT_REF_SLUG}"
```

## Codemagic

```yaml
cache_paths:
  - .dartvel/cache
```
