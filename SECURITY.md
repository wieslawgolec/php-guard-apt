# Security policy

## Reporting a vulnerability

Report vulnerabilities in the packaging, signing, or distribution
infrastructure to wieslawgolec@crazysales.com.au.

Do not open a public issue for security reports. Expect an acknowledgement
within 3 business days and a status update within 7 business days.

Vulnerabilities in `php-guard` itself should be reported to the upstream
project at https://github.com/wieslawgolec/php-guard.

## Signing key

| Field       | Value                                      |
|-------------|--------------------------------------------|
| Fingerprint | `83A9447CFD128D8AC1782BEB02C16DC0E54DFF6C`  |
| Key ID      | `02C16DC0E54DFF6C`                         |
| Expiration  | none (does not expire)                     |
| Algorithm   | RSA 4096                                   |

Verify a locally installed key:

```bash
gpg --show-keys --with-fingerprint /etc/apt/keyrings/php-guard.gpg
```

## Key rotation

Rotation is announced in [CHANGELOG.md](CHANGELOG.md) at least 14 days before
the old key is retired. During a rotation window, both the old and new keys
sign repository metadata. Users should confirm the new fingerprint from an
out-of-band source before updating.

If the signing key is compromised, the repository is re-signed with a new key
and an advisory is published in CHANGELOG.md and as a GitHub Security
Advisory on this repository.

## Supported releases

Security fixes are published for the Ubuntu releases listed as "supported" in
the README's support table.
