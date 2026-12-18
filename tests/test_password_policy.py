import re
import secrets
import string
from pathlib import Path

import pytest

from app.security import check_password

ROOT = Path(__file__).resolve().parents[1]
TFVARS = ROOT / "infra" / "live" / "terraform.tfvars"
SECRETS_MODULE = ROOT / "infra" / "modules" / "secrets" / "main.tf"


def tfvar(name: str) -> str:
    match = re.search(rf"^\s*{name}\s*=\s*\"?([^\"\n]+)\"?\s*$", TFVARS.read_text(), re.MULTILINE)
    assert match, f"{name} is missing in {TFVARS}"
    return match.group(1).strip()


MIN_LENGTH = int(tfvar("password_min_length"))
REQUIRE_SYMBOL = tfvar("password_require_symbol") == "true"


def password_block() -> str:
    text = SECRETS_MODULE.read_text()
    match = re.search(r'ephemeral "random_password" "db" \{(.*?)\n\}', text, re.DOTALL)
    assert match, "ephemeral random_password.db not found in the secrets module"
    return match.group(1)


def generate_like_terraform(length: int, min_each: int, special: bool) -> str:
    pools = [string.ascii_uppercase, string.ascii_lowercase, string.digits]
    if special:
        pools.append("-_+=")
    chars = [secrets.choice(pool) for pool in pools for _ in range(min_each)]
    everything = "".join(pools)
    chars += [secrets.choice(everything) for _ in range(length - len(chars))]
    secrets.SystemRandom().shuffle(chars)
    return "".join(chars)


def test_variant_values():
    assert MIN_LENGTH == 14
    assert REQUIRE_SYMBOL is False


def test_terraform_password_settings_follow_variant():
    block = password_block()
    assert re.search(r"length\s*=\s*max\(24,\s*var\.password_min_length\)", block)
    for key in ("min_upper", "min_lower", "min_numeric"):
        value = re.search(rf"{key}\s*=\s*(\d+)", block)
        assert value and int(value.group(1)) >= 1, key
    assert re.search(r"special\s*=\s*var\.password_require_symbol", block)


@pytest.mark.parametrize("attempt", range(50))
def test_generated_passwords_pass_the_policy(attempt):
    password = generate_like_terraform(max(24, MIN_LENGTH), 2, REQUIRE_SYMBOL)
    result = check_password(password, MIN_LENGTH, REQUIRE_SYMBOL)
    assert result["ok"], result


@pytest.mark.parametrize(
    "weak",
    ["password", "Thesis2026", "thesistopicsonly", "THESISTOPICS2026", "Short1Abc", "password123"],
)
def test_weak_passwords_are_rejected(weak):
    assert check_password(weak, MIN_LENGTH, REQUIRE_SYMBOL)["ok"] is False


def test_symbol_is_optional_for_this_variant():
    result = check_password("ThesisTopics2026Strong", MIN_LENGTH, REQUIRE_SYMBOL)
    assert result["ok"] is True
    assert result["rules"]["has_symbol"] is False


def test_symbol_is_enforced_when_required():
    assert check_password("ThesisTopics2026Strong", MIN_LENGTH, True)["ok"] is False
