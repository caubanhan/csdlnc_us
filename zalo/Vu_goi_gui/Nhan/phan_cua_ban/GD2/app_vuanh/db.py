"""Kết nối SQL Server và gọi thủ tục. Chỉnh chuỗi kết nối qua biến môi trường, không ghi cứng mật khẩu."""
import os
import time
from contextlib import contextmanager

import pyodbc

def _pick_driver() -> str:
    """Dùng driver chỉ định bằng biến môi trường, nếu không thì lấy bản ODBC Driver mới nhất đã cài."""
    chosen = os.getenv("FITLIFE_ODBC_DRIVER")
    if chosen:
        return chosen
    found = sorted(d for d in pyodbc.drivers() if d.startswith("ODBC Driver") and "SQL Server" in d)
    return found[-1] if found else "ODBC Driver 17 for SQL Server"


_DRIVER = _pick_driver()
_SERVER = os.getenv("FITLIFE_SERVER", "localhost")
_DATABASE = os.getenv("FITLIFE_DB", "FitLifeHub")


def _conn_str() -> str:
    user = os.getenv("FITLIFE_USER")
    if user:
        pwd = os.getenv("FITLIFE_PASSWORD", "")
        auth = f"UID={user};PWD={pwd};"
    else:
        auth = "Trusted_Connection=yes;"
    return (f"DRIVER={{{_DRIVER}}};SERVER={_SERVER};DATABASE={_DATABASE};"
            f"{auth}TrustServerCertificate=yes;")


@contextmanager
def connect():
    conn = pyodbc.connect(_conn_str(), autocommit=True)
    try:
        yield conn
    finally:
        conn.close()


def call_proc(proc: str, params: tuple = ()):
    """Gọi thủ tục, trả về (danh sách dict, số mili-giây). Chỉ chấp nhận tên thủ tục dạng sp_*."""
    if not proc.startswith("sp_") or not proc.replace("_", "").isalnum():
        raise ValueError("Tên thủ tục không hợp lệ")
    placeholders = ", ".join("?" for _ in params)
    sql = f"SET NOCOUNT ON; EXEC dbo.{proc} {placeholders}"
    with connect() as conn:
        cur = conn.cursor()
        start = time.perf_counter()
        cur.execute(sql, params)
        rows = []
        if cur.description:
            cols = [c[0] for c in cur.description]
            rows = [dict(zip(cols, r)) for r in cur.fetchall()]
        elapsed_ms = (time.perf_counter() - start) * 1000
    return rows, elapsed_ms
