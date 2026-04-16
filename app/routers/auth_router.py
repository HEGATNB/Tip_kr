import random
import secrets
from fastapi import APIRouter, HTTPException, status, Depends
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from app.models import User, Token
from app.auth import (
    fake_users_db, get_password_hash, verify_password,
    create_access_token, ACCESS_TOKEN_EXPIRE_MINUTES,
    auth_user, UserInDB, get_current_user
)
from app.database import get_db_connection
from datetime import timedelta
from slowapi import Limiter
from slowapi.util import get_remote_address
from fastapi import Request

router = APIRouter()
limiter = Limiter(key_func=get_remote_address)
security = HTTPBasic()  # Добавлено для задания 6.1


# Задание 6.1 - Базовая аутентификация
@router.get("/basic-login")
def basic_login(credentials: HTTPBasicCredentials = Depends(security)):
    # Проверка учетных данных
    correct_username = secrets.compare_digest(credentials.username.encode(), b"admin")
    correct_password = secrets.compare_digest(credentials.password.encode(), b"secret")

    if correct_username and correct_password:
        return {"message": "You got my secret, welcome"}

    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Incorrect username or password",
        headers={"WWW-Authenticate": "Basic"}
    )


# Задание 6.2 - Регистрация с Basic Auth
@router.post("/register-basic")
def register_basic(user: User):
    if user.username in fake_users_db:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="User already exists"
        )

    hashed_password = get_password_hash(user.password)
    user_in_db = UserInDB(username=user.username, hashed_password=hashed_password)
    fake_users_db[user.username] = user_in_db

    return {"message": f"User {user.username} registered successfully"}


@router.get("/login-basic")
def login_basic(current_user: UserInDB = Depends(auth_user)):
    return {"message": f"Welcome, {current_user.username}!"}


# Задание 6.4 - JWT аутентификация
def authenticate_user(username: str, password: str) -> bool:
    # Заглушка для задания 6.4
    return random.choice([True, False])


@router.post("/jwt-login", response_model=Token)
def jwt_login(user: User):
    if not authenticate_user(user.username, user.password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials"
        )

    access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    access_token = create_access_token(
        data={"sub": user.username}, expires_delta=access_token_expires
    )
    return {"access_token": access_token, "token_type": "bearer"}


# Задание 6.5 - Улучшенная регистрация с Rate Limiting
@router.post("/register", status_code=status.HTTP_201_CREATED)
@limiter.limit("1/minute")
def register(request: Request, user: User):
    conn = get_db_connection()
    cursor = conn.cursor()

    # Проверка существования пользователя
    cursor.execute("SELECT username FROM users WHERE username = ?", (user.username,))
    if cursor.fetchone():
        conn.close()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User already exists"
        )

    hashed_password = get_password_hash(user.password)
    cursor.execute(
        "INSERT INTO users (username, password) VALUES (?, ?)",
        (user.username, hashed_password)
    )
    conn.commit()
    conn.close()

    return {"message": "New user created"}


# Задание 6.5 - Улучшенный логин с Rate Limiting
@router.post("/login", response_model=Token)
@limiter.limit("5/minute")
def login(request: Request, user: User):
    conn = get_db_connection()
    cursor = conn.cursor()

    cursor.execute("SELECT username, password FROM users WHERE username = ?", (user.username,))
    db_user = cursor.fetchone()
    conn.close()

    # Защита от тайминг-атак
    if not db_user:
        # Искусственная задержка для предотвращения тайминг-атак
        secrets.compare_digest(user.username.encode(), user.username.encode())
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    username_correct = secrets.compare_digest(user.username.encode(), db_user['username'].encode())
    password_correct = verify_password(user.password, db_user['password'])

    if not (username_correct and password_correct):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authorization failed"
        )

    access_token_expires = timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    access_token = create_access_token(
        data={"sub": user.username}, expires_delta=access_token_expires
    )
    return {"access_token": access_token, "token_type": "bearer"}


# Задание 6.4 - Защищенный ресурс
@router.get("/protected_resource")
def protected_resource(username: str = Depends(get_current_user)):
    return {"message": "Access granted", "user": username}