import string

COMMON_PASSWORDS = {
    "password",
    "password1",
    "password123",
    "123456",
    "12345678",
    "123456789",
    "qwerty",
    "qwerty123",
    "admin",
    "admin123",
    "letmein",
    "welcome",
    "welcome1",
    "iloveyou",
    "monkey",
    "dragon",
    "football",
    "abc123",
    "111111",
    "postgres",
    "mysql",
    "root",
    "changeme",
    "secret",
    "passw0rd",
    "p@ssw0rd",
    "narxoz",
}


def check_password(password: str, min_length: int = 12, require_symbol: bool = True) -> dict:
    rules = {
        "min_length": len(password) >= min_length,
        "has_upper": any(c.isupper() for c in password),
        "has_lower": any(c.islower() for c in password),
        "has_digit": any(c.isdigit() for c in password),
        "has_symbol": any(c in string.punctuation for c in password),
        "not_common": password.lower() not in COMMON_PASSWORDS,
    }
    required = [name for name in rules if name != "has_symbol" or require_symbol]
    return {
        "ok": all(rules[name] for name in required),
        "min_length": min_length,
        "require_symbol": require_symbol,
        "rules": rules,
    }
