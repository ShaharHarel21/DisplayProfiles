# Releasing

To publish a version, add its notes as `release-notes/<version>.md` (for example `release-notes/1.7.1.md`) and merge to main. GitHub Actions builds the universal `DisplayProfiles.dmg` and publishes it as the latest release `v<version>`. You can also run the Release workflow from the Actions tab and type the version.

## Signing and notarization

If the secrets below are set, a release is signed with a Developer ID certificate and notarized. If they are missing, the release is built exactly as before, with ad-hoc signing. Pull request builds always stay unsigned (ad-hoc).

| Secret | What it is |
|---|---|
| `MACOS_CERT_P12` | The Developer ID Application certificate, as a base64-encoded `.p12` |
| `MACOS_CERT_PASSWORD` | Password for that `.p12` |
| `ASC_KEY_ID` | App Store Connect API key ID |
| `ASC_ISSUER_ID` | App Store Connect issuer ID |
| `ASC_KEY_P8` | The API key `.p8` file, as a base64-encoded file |

To encode a file for a secret: `base64 -i certificate.p12 | pbcopy`.
