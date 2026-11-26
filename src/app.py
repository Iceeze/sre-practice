import os
from pathlib import Path

from fastapi import Depends, FastAPI, Request
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from prometheus_fastapi_instrumentator import Instrumentator

from src.dependencies import check_database
from src.metrics import metrics_lifespan
from src.request_logging import log_requests
from src.routers import authors, books, loans, readers
from src.services.base import (
    ConflictError,
    DatabaseUnavailableError,
    NotFoundError,
    ServiceError,
)

app = FastAPI(
    title="Библиотека",
    version=os.getenv("VERSION", "v1.0.0"),
    lifespan=metrics_lifespan,
)
app.middleware("http")(log_requests)
Instrumentator(
    should_group_status_codes=False,
    should_instrument_requests_inprogress=True,
    excluded_handlers=[r"^/health/", r"^/static/"],
).instrument(app)
static_dir = Path(__file__).parent / "static"
app.mount("/static", StaticFiles(directory=static_dir), name="static")

app.include_router(authors.router)
app.include_router(books.router)
app.include_router(readers.router)
app.include_router(loans.router)


@app.exception_handler(ServiceError)
async def handle_service_error(_request: Request, error: ServiceError) -> JSONResponse:
    status_codes = {
        NotFoundError: 404,
        ConflictError: 409,
        DatabaseUnavailableError: 503,
    }
    return JSONResponse(
        status_code=status_codes[type(error)], content={"detail": str(error)}
    )


@app.get("/", include_in_schema=False)
def index() -> FileResponse:
    return FileResponse(static_dir / "index.html")


@app.get("/version")
def version() -> dict[str, str]:
    return {"version": app.version}


@app.get("/health/live")
def live() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/health/ready", dependencies=[Depends(check_database)])
def ready() -> dict[str, str]:
    return {"status": "ok"}
