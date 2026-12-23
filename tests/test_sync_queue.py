import os
import unittest
from datetime import datetime, timedelta, timezone
from uuid import uuid4

import psycopg

from app import config
from app.postgres_sync import (
    claim_sync_request,
    complete_sync_request,
    reset_stale_sync_requests,
    touch_sync_request,
)


@unittest.skipUnless(
    os.getenv("FIELDCLIMATE_SYNC_QUEUE_INTEGRATION") == "1",
    "PostgreSQL sync queue integration is enabled only in CI.",
)
class SyncQueueIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.worker_dsn = os.environ["FIELDCLIMATE_WORKER_TEST_DSN"]
        cls.api_dsn = os.environ["FIELDCLIMATE_API_TEST_DSN"]
        config.POSTGRES_DSN = cls.worker_dsn

    def test_api_request_is_single_flight_and_worker_recovers_stale_claim(self):
        requester = f"ci-test-{uuid4()}"
        with psycopg.connect(self.api_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "INSERT INTO fieldclimate.sync_requests(requested_by) VALUES (%s)",
                    (requester,),
                )

        # The API may read status fields only; private request identifiers and
        # worker error details remain inaccessible to the client role.
        with psycopg.connect(self.api_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT id, status, requested_at FROM fieldclimate.sync_requests WHERE status = 'queued'"
                )
                rows = cursor.fetchall()
                self.assertEqual(len(rows), 1)
                self.assertEqual(rows[0][1], "queued")

        for private_column in ("requested_by", "error_summary"):
            with self.assertRaises(psycopg.errors.InsufficientPrivilege):
                with psycopg.connect(self.api_dsn) as connection:
                    with connection.cursor() as cursor:
                        cursor.execute(
                            f"SELECT {private_column} FROM fieldclimate.sync_requests"
                        )

        with self.assertRaises(psycopg.errors.UniqueViolation):
            with psycopg.connect(self.api_dsn) as connection:
                with connection.cursor() as cursor:
                    cursor.execute(
                        "INSERT INTO fieldclimate.sync_requests(requested_by) VALUES (%s)",
                        (requester + "-second",),
                    )

        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    UPDATE fieldclimate.sync_requests
                    SET status = 'processing',
                        started_at = now() - interval '31 minutes'
                    WHERE requested_by = %s AND status = 'queued'
                    """,
                    (requester,),
                )
                self.assertEqual(cursor.rowcount, 1)

        reset_stale_sync_requests()

        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT id, status FROM fieldclimate.sync_requests WHERE requested_by = %s",
                    (requester,),
                )
                request_id, status = cursor.fetchone()
                self.assertEqual(status, "queued")

        claimed_id = claim_sync_request()
        self.assertEqual(claimed_id, request_id)

        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT status FROM fieldclimate.sync_requests WHERE id = %s",
                    (request_id,),
                )
                self.assertEqual(cursor.fetchone()[0], "processing")
                cursor.execute(
                    """
                    UPDATE fieldclimate.sync_requests
                    SET lease_heartbeat_at = now() - interval '5 minutes'
                    WHERE id = %s
                    """,
                    (request_id,),
                )

        self.assertTrue(touch_sync_request(request_id))
        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT started_at, lease_heartbeat_at FROM fieldclimate.sync_requests WHERE id = %s",
                    (request_id,),
                )
                started_at, heartbeat_at = cursor.fetchone()
                self.assertGreater(heartbeat_at, datetime.now(timezone.utc) - timedelta(minutes=1))
                self.assertLess(heartbeat_at - started_at, timedelta(minutes=2))

        complete_sync_request(request_id, "succeeded")
        self.assertFalse(touch_sync_request(request_id))

        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT status, finished_at FROM fieldclimate.sync_requests WHERE id = %s",
                    (request_id,),
                )
                status, finished_at = cursor.fetchone()
                self.assertEqual(status, "succeeded")
                self.assertIsNotNone(finished_at)
                cursor.execute(
                    "SELECT lease_heartbeat_at FROM fieldclimate.sync_requests WHERE id = %s",
                    (request_id,),
                )
                self.assertIsNone(cursor.fetchone()[0])


if __name__ == "__main__":
    unittest.main()
