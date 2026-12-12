"""Background jobs without Celery/Redis (TASK_RUNNER=inline, e.g. Render free plan).

A daemon thread in the API process runs:
  * draft reminders every hour,
  * the 30-day purge of deactivated accounts once a day.
On a free host the server sleeps when idle; the jobs run whenever it is awake,
and both are safe to run late or twice.
"""
import logging
import threading
import time

logger = logging.getLogger(__name__)

HOUR = 3600
_started = False
_lock = threading.Lock()


def run_jobs_once(tick: int) -> None:
    from app.workers import tasks

    try:
        tasks.send_draft_reminders_task.apply()
    except Exception:
        logger.exception("Inline draft reminders failed")
    if tick % 24 == 0:
        try:
            tasks.purge_expired_deactivated_accounts.apply()
        except Exception:
            logger.exception("Inline account purge failed")


def _loop(first_delay: int) -> None:
    time.sleep(first_delay)
    tick = 0
    while True:
        run_jobs_once(tick)
        tick += 1
        time.sleep(HOUR)


def start_inline_scheduler(first_delay: int = 60) -> bool:
    global _started
    with _lock:
        if _started:
            return False
        threading.Thread(target=_loop, args=(first_delay,), name="glance-inline-jobs", daemon=True).start()
        _started = True
        logger.info("Inline background jobs started (draft reminders hourly, purge daily).")
        return True
