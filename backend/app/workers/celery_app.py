from celery import Celery
from celery.schedules import crontab
from app.core.config import settings

celery_app = Celery(
    "glance_worker",
    broker=settings.REDIS_URL,
    backend=settings.REDIS_URL,
    include=["app.workers.tasks"],
)

celery_app.conf.update(
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    enable_utc=True,
    beat_schedule={
        "purge-deactivated-accounts-daily": {
            "task": "app.workers.tasks.purge_expired_deactivated_accounts",
            "schedule": crontab(hour=2, minute=0),  # Runs daily at 02:00 UTC
        },
        "draft-reminders-hourly": {
            "task": "app.workers.tasks.send_draft_reminders_task",
            "schedule": crontab(minute=15),  # every hour at :15
        },
    },
)
