from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.core.config import settings
from app.api.v1.auth import router as auth_router
from app.api.v1.patients import router as patients_router
from app.api.v1.assessments import router as assessments_router
from app.api.v1.screening import router as screening_router
from app.api.v1.notifications import router as notifications_router

app = FastAPI(title=settings.PROJECT_NAME, version="1.0.0")

if settings.DATABASE_URL.startswith("sqlite"):
    # No-Docker setup: SQLite has no Alembic run, so create the tables on start.
    from app.db import models  # noqa: F401  (registers every table)
    from app.db.session import Base, engine

    Base.metadata.create_all(bind=engine)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router)
app.include_router(patients_router)
app.include_router(assessments_router)
app.include_router(screening_router)
app.include_router(notifications_router)


@app.on_event("startup")
def _start_background_jobs():
    # Celery beat runs these when TASK_RUNNER=celery; inline mode runs them in-process.
    if settings.TASK_RUNNER.lower() == "inline" and settings.INLINE_SCHEDULER_ENABLED:
        from app.workers.inline_scheduler import start_inline_scheduler

        start_inline_scheduler()

@app.get("/v1/health")
def health_check():
    return {
        "status": "healthy",
        "environment": settings.ENV,
        "service": "GLANCE Backend API"
    }
