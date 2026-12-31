#!/usr/bin/python3
"""DB 테스트 페이지: 접속할 때마다 RDS에 한 줄 쓰고, 최근 기록을 읽어 보여 줍니다."""
import html
import json
import os
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg2

SERVER = os.environ["SERVER_NAME"]
ZONE = os.environ["SERVER_ZONE"]
CONFIG_URL = os.environ["DB_CONFIG_URL"]
CONFIG_FILE = os.environ.get("DB_CONFIG_FILE", "/run/db-page/db.json")
PORT = int(os.environ.get("PORT", "8080"))

CONFIG_LOCK = threading.Lock()  # 내려받는 중인 파일을 다른 요청이 읽지 않게 함

STYLE = """body{font-family:sans-serif;max-width:760px;margin:40px auto;padding:0 16px;color:#1f2733}
.ok{color:#1f7a3d}.no{color:#b3261e}td,th{padding:6px 14px 6px 0;text-align:left;border-bottom:1px solid #ddd}"""


def load_config():
    # DB 접속 정보는 IAM 역할로 S3에서 받음. DB가 아직 없으면 실패하고 다음 요청 때 다시 시도
    with CONFIG_LOCK:
        if not os.path.exists(CONFIG_FILE):
            subprocess.run(
                ["aws", "s3", "cp", "--only-show-errors", CONFIG_URL, CONFIG_FILE],
                check=True, timeout=20,
            )
        with open(CONFIG_FILE, encoding="utf-8") as f:
            return json.load(f)


def visit():
    c = load_config()
    conn = psycopg2.connect(
        host=c["host"], port=c["port"], dbname=c["dbname"], user=c["username"],
        password=c["password"], sslmode=c.get("sslmode", "require"), connect_timeout=5,
    )
    try:
        with conn, conn.cursor() as cur:
            cur.execute("SELECT pg_advisory_xact_lock(1)")  # 두 서버가 동시에 표를 만들지 않게 함
            cur.execute(
                "CREATE TABLE IF NOT EXISTS visits (id bigserial PRIMARY KEY,"
                " server text NOT NULL, created_at timestamptz NOT NULL DEFAULT now())"
            )
            cur.execute("INSERT INTO visits (server) VALUES (%s)", (SERVER,))
            cur.execute("SELECT count(*) FROM visits")
            total = cur.fetchone()[0]
            cur.execute("SHOW server_version")
            version = cur.fetchone()[0]
            cur.execute(
                "SELECT id, server, to_char(created_at AT TIME ZONE 'Asia/Seoul', 'MM-DD HH24:MI:SS')"
                " FROM visits ORDER BY id DESC LIMIT 10"
            )
            return c["host"], version, total, cur.fetchall()
    finally:
        conn.close()


def page():
    try:
        host, version, total, rows = visit()
    except Exception as e:  # 실습용: 원인을 서버 로그에 남김
        print(f"DB error: {type(e).__name__}: {e}", flush=True)
        return 503, (
            '<h2 class="no">DB 연결 안 됨</h2><p>DB를 만드는 중이면 몇 분 뒤 새로고침하세요. '
            f"오류 종류: {html.escape(type(e).__name__)}</p>"
        )
    body = "".join(
        f"<tr><td>{i}</td><td>{html.escape(s)}</td><td>{t}</td></tr>" for i, s, t in rows
    )
    return 200, (
        f'<h2 class="ok">DB 연결 성공</h2><p>PostgreSQL {html.escape(version)}<br>{html.escape(host)}</p>'
        f"<p>누적 방문 <b>{total}</b>회</p>"
        f"<table><tr><th>번호</th><th>처리한 서버</th><th>시각(한국)</th></tr>{body}</table>"
    )


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.split("?")[0] != "/db":
            self.send_error(404)
            return
        code, body = page()
        data = (
            f'<!doctype html><html lang="ko"><meta charset="utf-8"><title>DB test</title><style>{STYLE}</style>'
            f"<h1>지금 응답한 서버: {html.escape(SERVER)}</h1><p>{html.escape(ZONE)}</p>{body}</html>"
        ).encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
