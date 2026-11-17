"""debug_html.py — Вспомогательный скрипт для скачивания первой страницы реестра.

Скачивает HTML-код первой страницы списка экстремистских материалов с сайта
Мининформа РБ и сохраняет в файл page1.html для анализа верстки.
"""

from pathlib import Path
import sys

URL = "https://mininform.gov.by/ru/extrim-material-ru/"
OUTPUT_FILE = Path("page1.html")

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/124.0.0.0 Safari/537.36"
    )
}


def download_page() -> None:
    print(f"Загрузка: {URL}")
    try:
        import httpx

        with httpx.Client(headers=HEADERS, follow_redirects=True, timeout=30.0) as client:
            response = client.get(URL)
            response.raise_for_status()
            html = response.text
    except ImportError:
        import urllib.request

        req = urllib.request.Request(URL, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=30.0) as resp:
            html = resp.read().decode("utf-8", errors="replace")

    OUTPUT_FILE.write_text(html, encoding="utf-8")
    print(f"Успешно! Исходный код сохранён в {OUTPUT_FILE.resolve()} ({len(html)} символов).")


if __name__ == "__main__":
    download_page()
