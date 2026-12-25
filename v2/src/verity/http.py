"""Unified HTTP client built on httpx + tenacity (replaces 3 legacy gateways)."""

from __future__ import annotations

from typing import Any

import httpx
from tenacity import retry, retry_if_exception_type, stop_after_attempt, wait_exponential


class HttpClient:
    """Thin retrying HTTP client with explicit timeout and status checks."""

    def __init__(self, *, timeout_s: float = 30.0, max_attempts: int = 3) -> None:
        self._timeout_s = timeout_s
        self._max_attempts = max_attempts
        self._client = httpx.Client(timeout=timeout_s, follow_redirects=True)

    def get(self, url: str, *, params: dict[str, Any] | None = None, headers: dict[str, str] | None = None) -> httpx.Response:
        @retry(
            stop=stop_after_attempt(self._max_attempts),
            wait=wait_exponential(multiplier=0.5, min=0.5, max=8.0),
            retry=retry_if_exception_type((httpx.TransportError, httpx.HTTPStatusError)),
            reraise=True,
        )
        def _do_get() -> httpx.Response:
            response = self._client.get(url, params=params, headers=headers)
            if response.status_code in {429, 500, 502, 503, 504}:
                response.raise_for_status()
            return response

        response = _do_get()
        response.raise_for_status()
        return response

    def close(self) -> None:
        self._client.close()

    def __enter__(self) -> HttpClient:
        return self

    def __exit__(self, *_: object) -> None:
        self.close()
