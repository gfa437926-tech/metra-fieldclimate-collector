import asyncio
import time

import httpx

from . import config


class FieldClimateClient:
    def __init__(self):
        self._token: str | None = None
        self._token_expires_at = 0.0
        self._client = httpx.AsyncClient(
            base_url=config.API_BASE,
            timeout=httpx.Timeout(60.0, connect=15.0),
            headers={"Accept": "application/json"},
        )

    async def __aenter__(self):
        return self

    async def __aexit__(self, exc_type, exc, traceback):
        await self.aclose()

    async def aclose(self):
        await self._client.aclose()

    async def _access_token(self, force_refresh: bool = False) -> str:
        if (
            not force_refresh
            and self._token
            and time.time() < self._token_expires_at - 60
        ):
            return self._token

        async with httpx.AsyncClient(timeout=httpx.Timeout(30.0, connect=10.0)) as client:
            response = await client.post(
                config.TOKEN_URL,
                data={"grant_type": "client_credentials"},
                auth=(config.FIELDCLIMATE_CLIENT_ID, config.FIELDCLIMATE_CLIENT_SECRET),
                headers={"Accept": "application/json"},
            )
            response.raise_for_status()
            payload = response.json()

        token = payload.get("access_token")
        if not token:
            raise RuntimeError("OAuth response did not include access_token")

        expires_in = payload.get("expires_in", 3600)
        try:
            lifetime = max(60, int(expires_in))
        except (TypeError, ValueError):
            lifetime = 3600

        self._token = token
        self._token_expires_at = time.time() + lifetime
        return token

    async def get(self, path: str):
        token = await self._access_token()
        refreshed = False

        for attempt in range(5):
            try:
                response = await self._client.get(
                    path,
                    headers={"Authorization": f"Bearer {token}"},
                )
            except (httpx.TimeoutException, httpx.TransportError):
                if attempt == 4:
                    raise
                await asyncio.sleep(min(2 ** attempt, 30))
                continue

            if response.status_code == 401 and not refreshed:
                token = await self._access_token(force_refresh=True)
                refreshed = True
                continue

            if response.status_code == 429 or 500 <= response.status_code <= 599:
                if attempt == 4:
                    response.raise_for_status()

                retry_after = response.headers.get("Retry-After")
                try:
                    delay = float(retry_after) if retry_after else 2 ** attempt
                except ValueError:
                    delay = 2 ** attempt
                await asyncio.sleep(min(max(delay, 1.0), 30.0))
                continue

            response.raise_for_status()
            if response.status_code == 204:
                return None
            return response.json()

        raise RuntimeError("FieldClimate API request exhausted its retry budget")
