import os
from fastapi import FastAPI, Request, HTTPException, Depends
from fastapi.responses import JSONResponse
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from dotenv import load_dotenv
import secrets
from slowapi import Limiter, _rate_limit_exceeded_handler
from slowapi.util import get_remote_address
from slowapi.errors import RateLimitExceeded

from app.routers import auth_router, todo_router, rbac_router
from app.database import init_db

load_dotenv()

MODE = os.getenv("MODE", "DEV")
DOCS_USER = os.getenv("DOCS_USER", "admin")
DOCS_PASSWORD = os.getenv("DOCS_PASSWORD", "secret123")

limiter = Limiter(key_func=get_remote_address)

app = FastAPI(
    title="Server Apps Development API",
    docs_url=None if MODE == "PROD" else "/docs",
    redoc_url=None,
    openapi_url=None if MODE == "PROD" else "/openapi.json"
)

app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

init_db()

app.include_router(auth_router.router)
app.include_router(todo_router.router)
app.include_router(rbac_router.router)

security = HTTPBasic(auto_error=False)

# Задание 6.3 - Защита документации в DEV режиме
if MODE == "DEV":
    @app.get("/docs", include_in_schema=False)
    async def get_docs(request: Request, credentials: HTTPBasicCredentials = Depends(security)):
        if credentials is None:
            raise HTTPException(
                status_code=401,
                detail="Authentication required",
                headers={"WWW-Authenticate": "Basic"}
            )

        is_user_ok = secrets.compare_digest(credentials.username.encode(), DOCS_USER.encode())
        is_pass_ok = secrets.compare_digest(credentials.password.encode(), DOCS_PASSWORD.encode())

        if not (is_user_ok and is_pass_ok):
            raise HTTPException(
                status_code=401,
                detail="Invalid credentials",
                headers={"WWW-Authenticate": "Basic"}
            )

        from fastapi.openapi.docs import get_swagger_ui_html
        return get_swagger_ui_html(openapi_url="/openapi.json", title="Swagger UI")


    @app.get("/openapi.json", include_in_schema=False)
    async def get_openapi(credentials: HTTPBasicCredentials = Depends(security)):
        if credentials is None:
            raise HTTPException(
                status_code=401,
                detail="Authentication required",
                headers={"WWW-Authenticate": "Basic"}
            )

        is_user_ok = secrets.compare_digest(credentials.username.encode(), DOCS_USER.encode())
        is_pass_ok = secrets.compare_digest(credentials.password.encode(), DOCS_PASSWORD.encode())

        if not (is_user_ok and is_pass_ok):
            raise HTTPException(
                status_code=401,
                detail="Invalid credentials",
                headers={"WWW-Authenticate": "Basic"}
            )

        from fastapi.openapi.utils import get_openapi
        return get_openapi(title=app.title, version="1.0.0", routes=app.routes)

elif MODE == "PROD":
    # Задание 6.3 - Скрытие документации в PROD режиме
    @app.get("/docs", include_in_schema=False)
    @app.get("/redoc", include_in_schema=False)
    @app.get("/openapi.json", include_in_schema=False)
    async def disabled_docs():
        raise HTTPException(status_code=404, detail="Not Found")
else:
    raise ValueError(f"Invalid MODE: {MODE}. Must be DEV or PROD")


@app.get("/")
async def root():
    return {"message": "Server Apps Development API"}


@app.exception_handler(404)
async def not_found_handler(request: Request, exc: HTTPException):
    return JSONResponse(
        status_code=404,
        content={"detail": "Not Found"}
    )