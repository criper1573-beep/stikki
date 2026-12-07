#!/usr/bin/env python3
"""Печатает офлайн-ключ Stikki. Приватный ключ только из окружения, не из файла репозитория.

    STIKKI_LICENSE_PRIVATE_KEY='<seed base64>' python3 scripts/make-license.py --email a@b.ru --tier pro --issued 2026-12-08
"""
import argparse
import base64
import json
import os
import sys

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def main() -> int:
    parser = argparse.ArgumentParser(description="Подписать лицензию Stikki")
    parser.add_argument("--email", required=True)
    parser.add_argument("--tier", choices=["pro", "extended"], default="pro")
    parser.add_argument("--issued", required=True, help="Дата YYYY-MM-DD")
    args = parser.parse_args()
    raw = os.environ.get("STIKKI_LICENSE_PRIVATE_KEY", "").strip()
    if not raw:
        print("Нужна переменная окружения STIKKI_LICENSE_PRIVATE_KEY.", file=sys.stderr)
        return 1
    if "@" not in args.email or len(args.issued) != 10:
        print("Почта и дата должны быть настоящими: почта с @ и дата из 10 символов.", file=sys.stderr)
        return 1
    seed = base64.b64decode(raw)
    key = Ed25519PrivateKey.from_private_bytes(seed)
    payload = json.dumps(
        {"email": args.email, "issued": args.issued, "tier": args.tier},
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    print(f"STIKKI1.{b64url(payload)}.{b64url(key.sign(payload))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
