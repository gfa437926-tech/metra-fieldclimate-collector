import asyncio

from app.postgres_sync import main


if __name__ == "__main__":
    asyncio.run(main())
