import re
from pathlib import Path


def safe_filename(name: str | None) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]", "_", name or "file")
    return cleaned[:150] or "file"


class LocalStorage:
    def __init__(self, directory: str, prefix: str = ""):
        self.root = Path(directory)
        self.prefix = prefix
        self.root.mkdir(parents=True, exist_ok=True)

    def path(self, key: str) -> Path:
        return self.root / f"{self.prefix}{key}"

    def put(self, key: str, data: bytes, content_type: str) -> None:
        path = self.path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def get(self, key: str) -> bytes:
        return self.path(key).read_bytes()

    def url(self, key: str, expires: int, filename: str | None = None, content_type: str | None = None) -> str | None:
        return None

    def check(self) -> bool:
        return self.root.is_dir()


class S3Storage:
    def __init__(self, bucket: str, prefix: str = ""):
        import boto3
        from botocore.config import Config

        self.bucket = bucket
        self.prefix = prefix
        self.client = boto3.client("s3", config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}))

    def object_key(self, key: str) -> str:
        return f"{self.prefix}{key}"

    def put(self, key: str, data: bytes, content_type: str) -> None:
        self.client.put_object(Bucket=self.bucket, Key=self.object_key(key), Body=data, ContentType=content_type)

    def get(self, key: str) -> bytes:
        return self.client.get_object(Bucket=self.bucket, Key=self.object_key(key))["Body"].read()

    def url(self, key: str, expires: int, filename: str | None = None, content_type: str | None = None) -> str | None:
        params = {"Bucket": self.bucket, "Key": self.object_key(key)}
        if filename:
            params["ResponseContentDisposition"] = f'attachment; filename="{safe_filename(filename)}"'
        if content_type:
            params["ResponseContentType"] = content_type
        return self.client.generate_presigned_url("get_object", Params=params, ExpiresIn=expires)

    def check(self) -> bool:
        try:
            self.client.list_objects_v2(Bucket=self.bucket, Prefix=self.prefix, MaxKeys=1)
            return True
        except Exception:
            return False


class GCSStorage:
    def __init__(self, bucket: str, prefix: str = ""):
        from google.cloud import storage

        self.prefix = prefix
        self.bucket = storage.Client().bucket(bucket)

    def put(self, key: str, data: bytes, content_type: str) -> None:
        self.bucket.blob(f"{self.prefix}{key}").upload_from_string(data, content_type=content_type)

    def get(self, key: str) -> bytes:
        return self.bucket.blob(f"{self.prefix}{key}").download_as_bytes()

    def url(self, key: str, expires: int, filename: str | None = None, content_type: str | None = None) -> str | None:
        return None

    def check(self) -> bool:
        try:
            return self.bucket.exists()
        except Exception:
            return False


def make_storage(backend: str, bucket: str, prefix: str = ""):
    return {"local": LocalStorage, "s3": S3Storage, "gcs": GCSStorage}[backend](bucket, prefix)
