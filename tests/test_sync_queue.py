import os
import unittest
from uuid import uuid4

import psycopg

from app import config
from app.postgres_sync import (
    claim_sync_request,
    complete_sync_request,
    reset_stale_sync_requests,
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

        # The API's insert-only role cannot inspect queue rows or enqueue a
        # second active request because the partial unique index is single-flight.
        with self.assertRaises(psycopg.errors.InsufficientPrivilege):
            with psycopg.connect(self.api_dsn) as connection:
                with connection.cursor() as cursor:
                    cursor.execute(
                        "SELECT status FROM fieldclimate.sync_requests WHERE requested_by = %s",
                        (requester,),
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

        complete_sync_request(request_id, "succeeded")

        with psycopg.connect(self.worker_dsn) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT status, finished_at FROM fieldclimate.sync_requests WHERE id = %s",
                    (request_id,),
                )
                status, finished_at = cursor.fetchone()
                self.assertEqual(status, "succeeded")
                self.assertIsNotNone(finished_at)


if __name__ == "__main__":
    unittest.main()
