import os
import time
import uuid
from datetime import datetime, timezone

import boto3
from botocore.client import Config
from botocore.exceptions import ClientError
from flask import Flask, jsonify, request, Response
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST

app = Flask(__name__)
# чтобы русский текст в ответах не превращался в \uXXXX
app.json.ensure_ascii = False

S3_ENDPOINT = os.getenv("S3_ENDPOINT", "http://seaweedfs:8333")
# адрес хранилища, который виден снаружи (для временных ссылок)
S3_PUBLIC_ENDPOINT = os.getenv("S3_PUBLIC_ENDPOINT", "http://localhost:8333")
S3_ACCESS_KEY = os.getenv("S3_ACCESS_KEY")
S3_SECRET_KEY = os.getenv("S3_SECRET_KEY")
BUCKET = os.getenv("S3_BUCKET", "files")
# максимальный размер файла 20 МБ
MAX_SIZE = 20 * 1024 * 1024


def make_client(endpoint):
    return boto3.client(
        "s3",
        endpoint_url=endpoint,
        aws_access_key_id=S3_ACCESS_KEY,
        aws_secret_access_key=S3_SECRET_KEY,
        region_name="us-east-1",
        config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
    )


s3 = make_client(S3_ENDPOINT)
# отдельный клиент для подписи ссылок: в подпись входит адрес, поэтому он должен быть внешним
s3_public = make_client(S3_PUBLIC_ENDPOINT)

# метрики
OPS = Counter("app_file_operations_total", "Операции с файлами", ["operation", "result"])
BYTES_IN = Counter("app_uploaded_bytes_total", "Загружено байт")
BYTES_OUT = Counter("app_downloaded_bytes_total", "Отдано байт")
S3_LATENCY = Histogram(
    "app_s3_duration_seconds",
    "Время операций с хранилищем",
    ["operation"],
    buckets=[0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
)
FILE_SIZE = Histogram(
    "app_upload_size_bytes",
    "Размер загружаемых файлов",
    buckets=[1024, 10 * 1024, 100 * 1024, 1024 * 1024, 5 * 1024 * 1024, 20 * 1024 * 1024],
)


def ensure_bucket():
    # хранилище стартует не сразу, пробуем несколько раз
    for i in range(30):
        try:
            s3.head_bucket(Bucket=BUCKET)
            return
        except ClientError:
            try:
                s3.create_bucket(Bucket=BUCKET)
                print("создан бакет", BUCKET, flush=True)
                return
            except Exception as e:
                print("не получилось создать бакет:", e, flush=True)
        except Exception as e:
            print("хранилище еще не готово:", e, flush=True)
        time.sleep(2)


def get_user():
    return request.headers.get("X-User", "anonymous")


@app.route("/files", methods=["POST"])
def upload():
    user = get_user()
    f = request.files.get("file")
    if f is None:
        OPS.labels("upload", "bad_request").inc()
        return jsonify({"error": "нужен файл в поле file"}), 400

    data = f.read()
    if len(data) > MAX_SIZE:
        OPS.labels("upload", "too_large").inc()
        return jsonify({"error": "файл больше 20 МБ"}), 413

    # ключ: пользователь/дата/uuid-имя. По префиксу пользователя можно быстро получить его файлы
    day = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    file_id = uuid.uuid4().hex
    key = f"{user}/{day}/{file_id}-{f.filename}"

    start = time.time()
    try:
        s3.put_object(
            Bucket=BUCKET,
            Key=key,
            Body=data,
            ContentType=f.mimetype or "application/octet-stream",
            Metadata={"owner": user, "original-name": f.filename},
        )
    except Exception as e:
        OPS.labels("upload", "error").inc()
        return jsonify({"error": str(e)}), 500
    S3_LATENCY.labels("put").observe(time.time() - start)

    OPS.labels("upload", "ok").inc()
    BYTES_IN.inc(len(data))
    FILE_SIZE.observe(len(data))
    return jsonify({"key": key, "size": len(data)}), 201


@app.route("/files", methods=["GET"])
def list_files():
    user = get_user()
    start = time.time()
    resp = s3.list_objects_v2(Bucket=BUCKET, Prefix=user + "/", MaxKeys=1000)
    S3_LATENCY.labels("list").observe(time.time() - start)

    files = []
    for obj in resp.get("Contents", []):
        files.append({
            "key": obj["Key"],
            "size": obj["Size"],
            "modified": obj["LastModified"].isoformat(),
        })
    OPS.labels("list", "ok").inc()
    return jsonify({"count": len(files), "files": files})


def check_owner(key):
    # пользователь может работать только со своими файлами
    return key.startswith(get_user() + "/")


@app.route("/files/<path:key>", methods=["GET"])
def download(key):
    if not check_owner(key):
        OPS.labels("download", "forbidden").inc()
        return jsonify({"error": "чужой файл"}), 403

    start = time.time()
    try:
        obj = s3.get_object(Bucket=BUCKET, Key=key)
        data = obj["Body"].read()
    except ClientError:
        OPS.labels("download", "not_found").inc()
        return jsonify({"error": "файл не найден"}), 404
    S3_LATENCY.labels("get").observe(time.time() - start)

    OPS.labels("download", "ok").inc()
    BYTES_OUT.inc(len(data))
    return Response(data, mimetype=obj.get("ContentType", "application/octet-stream"))


@app.route("/links/<path:key>", methods=["GET"])
def link(key):
    # временная ссылка, по которой файл можно скачать напрямую из хранилища
    if not check_owner(key):
        OPS.labels("link", "forbidden").inc()
        return jsonify({"error": "чужой файл"}), 403
    url = s3_public.generate_presigned_url(
        "get_object", Params={"Bucket": BUCKET, "Key": key}, ExpiresIn=300
    )
    OPS.labels("link", "ok").inc()
    return jsonify({"url": url, "expires_in": 300})


@app.route("/files/<path:key>", methods=["DELETE"])
def delete(key):
    if not check_owner(key):
        OPS.labels("delete", "forbidden").inc()
        return jsonify({"error": "чужой файл"}), 403
    start = time.time()
    s3.delete_object(Bucket=BUCKET, Key=key)
    S3_LATENCY.labels("delete").observe(time.time() - start)
    OPS.labels("delete", "ok").inc()
    return jsonify({"deleted": key})


@app.route("/health")
def health():
    try:
        s3.head_bucket(Bucket=BUCKET)
        return jsonify({"status": "ok"})
    except Exception:
        return jsonify({"status": "хранилище недоступно"}), 503


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


ensure_bucket()
