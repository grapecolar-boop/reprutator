"""test_sign.py — Unit tests for scripts/sign.py."""

from __future__ import annotations

import base64
from pathlib import Path
import pytest

from cryptography.hazmat.primitives.asymmetric import ed25519
from scripts.sign import (
    generate_keypair,
    load_private_key,
    load_public_key,
    main,
    sign_file,
    verify_file,
)


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------


@pytest.fixture
def keypair_paths(tmp_path: Path) -> tuple[Path, Path]:
    priv = tmp_path / "test_ed25519.key"
    pub = tmp_path / "test_ed25519.pub"
    generate_keypair(priv, pub)
    return priv, pub


@pytest.fixture
def sample_file(tmp_path: Path) -> Path:
    f = tmp_path / "sample.json"
    f.write_text('{"schema": 1, "test": true}', encoding="utf-8")
    return f


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------


def test_generate_and_load_keys(keypair_paths: tuple[Path, Path]) -> None:
    priv_path, pub_path = keypair_paths
    assert priv_path.exists()
    assert pub_path.exists()

    priv_key = load_private_key(priv_path)
    assert isinstance(priv_key, ed25519.Ed25519PrivateKey)

    pub_key = load_public_key(pub_path)
    assert isinstance(pub_key, ed25519.Ed25519PublicKey)

    # Deriving public key from private key path
    derived_pub = load_public_key(priv_path)
    assert isinstance(derived_pub, ed25519.Ed25519PublicKey)


def test_sign_and_verify_success(
    sample_file: Path, keypair_paths: tuple[Path, Path], tmp_path: Path
) -> None:
    priv_path, pub_path = keypair_paths
    sig_path = tmp_path / "sample.json.sig"

    priv_key = load_private_key(priv_path)
    pub_key = load_public_key(pub_path)

    # Sign file
    sig_bytes = sign_file(sample_file, priv_key, sig_path)
    assert len(sig_bytes) == 64
    assert sig_path.exists()

    # Content in sig_path is base64 string
    sig_content = sig_path.read_text(encoding="utf-8").strip()
    assert len(base64.b64decode(sig_content)) == 64

    # Verify signature
    assert verify_file(sample_file, sig_path, pub_key) is True


def test_tampered_file_rejected(
    sample_file: Path, keypair_paths: tuple[Path, Path], tmp_path: Path
) -> None:
    priv_path, pub_path = keypair_paths
    sig_path = tmp_path / "sample.json.sig"

    priv_key = load_private_key(priv_path)
    pub_key = load_public_key(pub_path)

    sign_file(sample_file, priv_key, sig_path)

    # Tamper with the data file
    sample_file.write_text('{"schema": 1, "test": false, "tampered": true}', encoding="utf-8")

    assert verify_file(sample_file, sig_path, pub_key) is False


def test_tampered_signature_rejected(
    sample_file: Path, keypair_paths: tuple[Path, Path], tmp_path: Path
) -> None:
    priv_path, pub_path = keypair_paths
    sig_path = tmp_path / "sample.json.sig"

    priv_key = load_private_key(priv_path)
    pub_key = load_public_key(pub_path)

    sign_file(sample_file, priv_key, sig_path)

    # Corrupt the signature file
    sig_path.write_text(base64.b64encode(b"0" * 64).decode("ascii"), encoding="utf-8")

    assert verify_file(sample_file, sig_path, pub_key) is False


def test_raw_binary_mode(
    sample_file: Path, keypair_paths: tuple[Path, Path], tmp_path: Path
) -> None:
    priv_path, pub_path = keypair_paths
    sig_path = tmp_path / "sample.bin.sig"

    priv_key = load_private_key(priv_path)
    pub_key = load_public_key(pub_path)

    sign_file(sample_file, priv_key, sig_path, raw_binary=True)
    assert len(sig_path.read_bytes()) == 64

    assert verify_file(sample_file, sig_path, pub_key) is True


def test_sign_cli_end_to_end(sample_file: Path, tmp_path: Path) -> None:
    # 1. Generate key via CLI
    key_prefix = tmp_path / "mykey"
    assert main(["--generate-key", str(key_prefix)]) == 0

    priv_file = Path(f"{key_prefix}.key")
    pub_file = Path(f"{key_prefix}.pub")
    assert priv_file.exists()
    assert pub_file.exists()

    # 2. Sign file via CLI
    sig_file = tmp_path / "sample.json.sig"
    assert main(["-f", str(sample_file), "-k", str(priv_file), "-o", str(sig_file)]) == 0
    assert sig_file.exists()

    # 3. Verify via CLI with public key
    assert main(["--verify", "-f", str(sample_file), "-k", str(pub_file), "--sig", str(sig_file)]) == 0

    # 4. Fail when key is missing
    assert main(["-f", str(sample_file)]) == 1
