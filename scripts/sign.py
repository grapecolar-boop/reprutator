"""sign.py — Подпись list.json приватным ключом Ed25519.

Соответствует разделу 4.4 и 9 спецификации docs/SPEC.md:
- Алгоритм: Ed25519.
- Принимает путь к приватному ключу из аргументов CLI.
- Создает файл подписи list.json.sig (по умолчанию в формате Base64).
- Приватный ключ никогда не хранится в репозитории и не передается по сети.
- Включает режим верификации (--verify) и генерации ключей (--generate-key).
"""

from __future__ import annotations

import argparse
import base64
import logging
import sys
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519

logger = logging.getLogger(__name__)

DEFAULT_FILE_TO_SIGN = Path("list.json")
DEFAULT_SIG_OUTPUT = Path("list.json.sig")


# ---------------------------------------------------------------------------
# Key Management Helpers
# ---------------------------------------------------------------------------


def generate_keypair(private_path: Path, public_path: Path) -> None:
    """Generate an Ed25519 keypair and save as PEM files."""
    private_key = ed25519.Ed25519PrivateKey.generate()
    public_key = private_key.public_key()

    private_path.parent.mkdir(parents=True, exist_ok=True)
    public_path.parent.mkdir(parents=True, exist_ok=True)

    priv_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )
    pub_pem = public_key.public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo,
    )

    private_path.write_bytes(priv_pem)
    public_path.write_bytes(pub_pem)
    logger.info("Generated private key -> %s", private_path)
    logger.info("Generated public key  -> %s", public_path)


def load_private_key(path: Path) -> ed25519.Ed25519PrivateKey:
    """Load an Ed25519 private key from PEM, OpenSSH, or raw 32-byte seed file."""
    if not path.exists():
        raise FileNotFoundError(f"Private key file not found: {path}")

    data = path.read_bytes()

    # 1. Try PEM
    try:
        key = serialization.load_pem_private_key(data, password=None)
        if isinstance(key, ed25519.Ed25519PrivateKey):
            return key
    except Exception:
        pass

    # 2. Try OpenSSH
    try:
        key = serialization.load_ssh_private_key(data, password=None)
        if isinstance(key, ed25519.Ed25519PrivateKey):
            return key
    except Exception:
        pass

    # 3. Try raw 32-byte private seed
    if len(data) == 32:
        return ed25519.Ed25519PrivateKey.from_private_bytes(data)

    raise ValueError(
        f"Unable to parse Ed25519 private key from '{path}'. "
        "Supported formats: PKCS#8 PEM, OpenSSH, or raw 32-byte binary seed."
    )


def load_public_key(path: Path) -> ed25519.Ed25519PublicKey:
    """Load an Ed25519 public key from PEM, OpenSSH, raw 32-byte key, or derive from private key."""
    if not path.exists():
        raise FileNotFoundError(f"Key file not found: {path}")

    data = path.read_bytes()

    # 1. Try SubjectPublicKeyInfo PEM
    try:
        key = serialization.load_pem_public_key(data)
        if isinstance(key, ed25519.Ed25519PublicKey):
            return key
    except Exception:
        pass

    # 2. Try OpenSSH public key
    try:
        key = serialization.load_ssh_public_key(data)
        if isinstance(key, ed25519.Ed25519PublicKey):
            return key
    except Exception:
        pass

    # 3. Try raw 32-byte public key
    if len(data) == 32:
        return ed25519.Ed25519PublicKey.from_public_bytes(data)

    # 4. If user passed private key instead, derive public key from it
    try:
        priv = load_private_key(path)
        return priv.public_key()
    except Exception:
        pass

    raise ValueError(
        f"Unable to parse Ed25519 public key from '{path}'. "
        "Supported formats: SubjectPublicKeyInfo PEM, OpenSSH, or raw 32-byte binary key."
    )


# ---------------------------------------------------------------------------
# Signing & Verification
# ---------------------------------------------------------------------------


def sign_file(
    file_path: Path,
    private_key: ed25519.Ed25519PrivateKey,
    output_sig_path: Path,
    raw_binary: bool = False,
) -> bytes:
    """Sign file contents and write signature (base64 string by default) to output_sig_path."""
    if not file_path.exists():
        raise FileNotFoundError(f"File to sign not found: {file_path}")

    content = file_path.read_bytes()
    signature = private_key.sign(content)

    output_sig_path.parent.mkdir(parents=True, exist_ok=True)
    if raw_binary:
        output_sig_path.write_bytes(signature)
    else:
        sig_b64 = base64.b64encode(signature).decode("ascii")
        output_sig_path.write_text(sig_b64 + "\n", encoding="utf-8")

    return signature


def verify_file(
    file_path: Path,
    sig_path: Path,
    public_key: ed25519.Ed25519PublicKey,
) -> bool:
    """Verify file signature. Supports both base64-encoded and raw binary signatures."""
    if not file_path.exists():
        raise FileNotFoundError(f"Data file not found: {file_path}")
    if not sig_path.exists():
        raise FileNotFoundError(f"Signature file not found: {sig_path}")

    content = file_path.read_bytes()
    raw = sig_path.read_bytes()

    if len(raw) == 64:
        signature = raw
    else:
        sig_str = raw.decode("utf-8", errors="ignore").strip()
        try:
            signature = base64.b64decode(sig_str)
        except Exception as e:
            logger.error("Failed to base64-decode signature from %s: %s", sig_path, e)
            return False

    if len(signature) != 64:
        logger.error("Invalid signature length (%d bytes, expected 64)", len(signature))
        return False

    try:
        public_key.verify(signature, content)
        return True
    except InvalidSignature:
        return False


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Sign list.json using an Ed25519 private key or verify an existing signature."
    )
    parser.add_argument(
        "-f",
        "--file",
        type=Path,
        default=DEFAULT_FILE_TO_SIGN,
        help="Path to file to sign (default: %(default)s).",
    )
    parser.add_argument(
        "-k",
        "--key",
        type=Path,
        default=None,
        help="Path to Ed25519 private key (required for signing) or public key (for verification).",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=None,
        help="Path to signature output file (default: <file>.sig).",
    )
    parser.add_argument(
        "--raw-binary",
        action="store_true",
        help="Output raw binary signature instead of Base64 text.",
    )
    parser.add_argument(
        "--verify",
        action="store_true",
        help="Verify signature of --file using --key (public or private) and signature file.",
    )
    parser.add_argument(
        "--sig",
        type=Path,
        default=None,
        help="Path to signature file to verify (default: <file>.sig).",
    )
    parser.add_argument(
        "--generate-key",
        type=str,
        metavar="PREFIX",
        default=None,
        help="Generate a new keypair (<PREFIX>.key and <PREFIX>.pub) and exit.",
    )
    parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Enable debug logging.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )

    # 1. Key generation mode
    if args.generate_key:
        priv_path = Path(f"{args.generate_key}.key")
        pub_path = Path(f"{args.generate_key}.pub")
        generate_keypair(priv_path, pub_path)
        print(f"Generated Ed25519 keypair:\n  Private key: {priv_path}\n  Public key:  {pub_path}")
        return 0

    # Key argument check
    if not args.key:
        logger.error("Error: --key <path> is required for signing or verification.")
        return 1

    sig_path = args.output or args.sig or Path(f"{args.file}.sig")

    # 2. Verification mode
    if args.verify:
        try:
            pub_key = load_public_key(args.key)
        except Exception as e:
            logger.error("Failed to load key: %s", e)
            return 1

        is_valid = verify_file(args.file, sig_path, pub_key)
        if is_valid:
            print(f"OK: Signature {sig_path} is VALID for {args.file}.")
            return 0
        else:
            print(f"FAIL: Signature {sig_path} is INVALID for {args.file}!")
            return 1

    # 3. Signing mode (default)
    try:
        priv_key = load_private_key(args.key)
    except Exception as e:
        logger.error("Failed to load private key: %s", e)
        return 1

    try:
        sign_file(args.file, priv_key, sig_path, raw_binary=args.raw_binary)
        print(f"Successfully signed {args.file} -> {sig_path}")
        return 0
    except Exception as e:
        logger.error("Signing failed: %s", e)
        return 1


if __name__ == "__main__":
    sys.exit(main())
