# Map, Part, and Pack Protection Format (OBI2)

This document describes how **obi94** handles digital signing and author verification for `.obimap` (`kind = "map"`), `.obipart` (`kind = "part"`), and `.obipack` (`kind = "pack"`) files.

## 1. `OBI2` Container Structure

The binary `OBI2` container (`scripts/maps/obi_container.gd`) starts with a 20-byte header followed by:
1. `meta` — Godot `Dictionary` (`var_to_bytes`, uncompressed).
2. `body` — `payload` dictionary (`var_to_bytes`, compressed with `zstd`).

### Security Fields in `meta`

| Field | Type | Description |
| --- | --- | --- |
| `content_sha` | `String` | SHA-256 (64 hex chars) of the uncompressed `body` bytes. |
| `protected` | `bool` | Whether author signature protection is enabled. |
| `pub` | `String` | Author's RSA-2048 public key in PEM format. |
| `author_id` | `String` | First 12 uppercase hex chars of SHA-256 of `pub.strip_edges()`. |
| `sig` | `String` | Base64-encoded RSA-SHA256 signature. |

For display in the UI, short human-readable codes are formatted as:
- **Author ID:** `XXXX-XXXX-XXXX` (12 chars of `author_id` with dashes).
- **Map / Pack Code:** `XXXX-XXXX` (first 8 uppercase chars of `content_sha` with dashes).

## 2. Signature Verification Algorithm

1. Decompress `body` and compute `actual_sha = sha256_hex(body)`.
2. If `meta.content_sha` is non-empty and `meta.content_sha != actual_sha` → status `invalid`.
3. If neither `sig` nor `pub` is present in `meta` → status `unsigned`.
4. Compute `expected_id = sha256_hex(utf8(meta.pub.strip()))[0..12].upper()`.
5. Check `meta.author_id == expected_id`.
6. Compute digest `digest = sha256_raw(utf8(kind + ":" + actual_sha))` (where `kind` is `"map"`, `"part"`, or `"pack"`).
7. Verify RSA signature `base64_decode(meta.sig)` against `digest` using `meta.pub`. If valid → status `valid`, otherwise `invalid`.

## 3. Usage with External Platforms (mod.io, etc.)

* When publishing a map or pack on **mod.io** (or another site), authors can list:
  * their **Author ID** (`XXXX-XXXX-XXXX`),
  * the **Map / Pack Code** (`XXXX-XXXX`).
* Players who download the file see the same values in the Workshop, Lobby, pack import dialog, and match HUD. The local `user://trusted_authors.json` database (`TrustStore`) warns players if a file with the same name is replaced by a different author.
* To transfer your **Author ID** to a new PC, export/import `user://author_private.key` using the **Backup Key** / **Restore Key** buttons in the Workshop.
