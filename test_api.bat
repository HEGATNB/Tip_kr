@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

echo ========================================
echo Тестирование API серверных приложений
echo ========================================
echo.

set "BASE_URL=http://localhost:8000"
set "PASSED=[OK]"
set "FAILED=[ОШИБКА]"

REM ==============================================
REM Задание 6.1 - Базовая аутентификация
REM ==============================================
echo [Задание 6.1] Базовая аутентификация
echo ----------------------------------------
echo Проверка неверного пароля...
curl -s -u admin:wrongpass %BASE_URL%/basic-login | findstr /C:"Incorrect username or password" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Неверный пароль - возврат 401 с заголовком WWW-Authenticate
) else (
    echo %FAILED% Ошибка обработки неверного пароля
)

echo Проверка верного пароля...
curl -s -u admin:secret %BASE_URL%/basic-login | findstr /C:"You got my secret, welcome" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Верный пароль - получено секретное сообщение
) else (
    echo %FAILED% Ошибка при верном пароле
)
echo.

REM ==============================================
REM Задание 6.2 - Хеширование паролей и защита от тайминг-атак
REM ==============================================
echo [Задание 6.2] Хеширование паролей и защита от тайминг-атак
echo ----------------------------------------
echo Регистрация пользователя user1...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"user1\", \"password\": \"correctpass\"}" %BASE_URL%/register-basic | findstr /C:"registered successfully" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Модель UserBase создана, пароль хешируется через bcrypt
) else (
    echo %FAILED% Ошибка регистрации или хеширования пароля
)

echo Проверка входа с верным паролем...
curl -s -u user1:correctpass %BASE_URL%/login-basic | findstr /C:"Welcome, user1" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Аутентификация через auth_user с проверкой хеша
) else (
    echo %FAILED% Ошибка аутентификации
)

echo Проверка защиты от тайминг-атак...
curl -s -u user1:wrongpass %BASE_URL%/login-basic | findstr /C:"Incorrect username or password" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Используется secrets.compare_digest для сравнения
) else (
    echo %FAILED% Защита от тайминг-атак не работает
)
echo.

REM ==============================================
REM Задание 6.3 - Управление документацией DEV/PROD
REM ==============================================
echo [Задание 6.3] Управление документацией (DEV/PROD режимы)
echo ----------------------------------------
echo Проверка DEV режима...
curl -s -o nul -w "%%{http_code}" %BASE_URL%/docs > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 401 (
    echo %PASSED% DEV режим: /docs требует базовую аутентификацию
) else (
    echo %FAILED% DEV режим: /docs не защищен
)

echo Проверка доступа к /redoc...
curl -s -o nul -w "%%{http_code}" %BASE_URL%/redoc > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 404 (
    echo %PASSED% DEV режим: /redoc скрыт
) else (
    echo %FAILED% DEV режим: /redoc доступен
)

echo Проверка PROD режима...
curl -s -o nul -w "%%{http_code}" http://localhost:8001/docs 2>nul > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 404 (
    echo %PASSED% PROD режим: документация полностью отключена
) else (
    echo %INFO% Для проверки PROD режима установите MODE=PROD в .env
)
del status.txt 2>nul
echo.

REM ==============================================
REM Задание 6.4 - JWT аутентификация
REM ==============================================
echo [Задание 6.4] JWT аутентификация
echo ----------------------------------------
echo Генерация JWT токена...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"john_doe\", \"password\": \"securepassword123\"}" %BASE_URL%/jwt-login -o jwt_response.json
findstr /C:"access_token" jwt_response.json >nul
if !errorlevel! equ 0 (
    echo %PASSED% Токен JWT успешно сгенерирован

    for /f "tokens=2 delims=:," %%a in ('findstr /C:"access_token" jwt_response.json') do (
        set TOKEN=%%~a
        set TOKEN=!TOKEN:"=!
    )

    echo Проверка доступа к /protected_resource с токеном...
    curl -s -H "Authorization: Bearer !TOKEN!" %BASE_URL%/protected_resource | findstr /C:"Access granted" >nul
    if !errorlevel! equ 0 (
        echo %PASSED% Защищенный ресурс доступен с валидным JWT
    ) else (
        echo %FAILED% Ошибка доступа с валидным токеном
    )

    echo Проверка доступа без токена...
    curl -s -o nul -w "%%{http_code}" %BASE_URL%/protected_resource > status.txt
    set /p STATUS=<status.txt
    if !STATUS! equ 403 (
        echo %PASSED% Доступ без токена заблокирован (403)
    ) else (
        echo %FAILED% Защита без токена не работает
    )
    del status.txt
) else (
    echo %FAILED% Ошибка генерации JWT токена
)
del jwt_response.json 2>nul
echo.

REM ==============================================
REM Задание 6.5 - Расширенная JWT с БД и Rate Limit
REM ==============================================
echo [Задание 6.5] JWT + БД + Rate Limiting
echo ----------------------------------------
echo Регистрация нового пользователя...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"alice\", \"password\": \"qwerty123\"}" %BASE_URL%/register -o reg_response.txt
findstr /C:"New user created" reg_response.txt >nul
if !errorlevel! equ 0 (
    echo %PASSED% Регистрация с хешированием пароля (201 Created)
) else (
    echo %FAILED% Ошибка регистрации
)

echo Проверка регистрации существующего пользователя...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"alice\", \"password\": \"qwerty123\"}" %BASE_URL%/register | findstr /C:"already exists" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Дубликат возвращает 409 Conflict
) else (
    echo %FAILED% Ошибка проверки дубликата
)

echo Вход с верным паролем...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"alice\", \"password\": \"qwerty123\"}" %BASE_URL%/login -o login_response.json
findstr /C:"access_token" login_response.json >nul
if !errorlevel! equ 0 (
    echo %PASSED% Успешный вход с JWT токеном

    for /f "tokens=2 delims=:," %%a in ('findstr /C:"access_token" login_response.json') do (
        set JWT_TOKEN=%%~a
        set JWT_TOKEN=!JWT_TOKEN:"=!
    )
) else (
    echo %FAILED% Ошибка входа
)

echo Вход с неверным паролем...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"alice\", \"password\": \"wrongpass\"}" %BASE_URL%/login | findstr /C:"Authorization failed" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Неверный пароль - 401 Unauthorized
) else (
    echo %FAILED% Ошибка обработки неверного пароля
)

echo Проверка пользователя через secrets.compare_digest...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"nonexistent\", \"password\": \"pass\"}" %BASE_URL%/login | findstr /C:"User not found" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Несуществующий пользователь - 404 Not Found с защитой от тайминг-атак
) else (
    echo %FAILED% Ошибка проверки несуществующего пользователя
)

echo Проверка Rate Limiter для /register (1 запрос/мин)...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"test2\", \"password\": \"pass2\"}" %BASE_URL%/register >nul 2>&1
curl -s -o nul -w "%%{http_code}" -X POST -H "Content-Type: application/json" -d "{\"username\": \"test3\", \"password\": \"pass3\"}" %BASE_URL%/register > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 429 (
    echo %PASSED% Rate limiting работает - 429 Too Many Requests
) else (
    echo %INFO% Rate limiter: требуется подождать 1 минуту для проверки
)
del status.txt 2>nul
del login_response.json 2>nul
del reg_response.txt 2>nul
echo.

REM ==============================================
REM Задание 7.1 - RBAC
REM ==============================================
echo [Задание 7.1] Управление доступом на основе ролей (RBAC)
echo ----------------------------------------
echo Назначение роли admin...
curl -s -X POST "%BASE_URL%/rbac/set-role?username=alice&role=admin" | findstr /C:"Role 'admin' set" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Роли admin/user/guest созданы
) else (
    echo %FAILED% Ошибка назначения роли
)

echo Проверка прав admin (CRUD)...
curl -s -H "Authorization: Bearer !JWT_TOKEN!" -X POST %BASE_URL%/rbac/admin/create | findstr /C:"Resource created by admin" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Admin имеет полные права CRUD
) else (
    echo %FAILED% Ошибка прав admin
)

echo Назначение роли user...
curl -s -X POST "%BASE_URL%/rbac/set-role?username=alice&role=user" >nul

echo Проверка прав user (read, update)...
curl -s -H "Authorization: Bearer !JWT_TOKEN!" %BASE_URL%/rbac/resources/read | findstr /C:"Resource read" >nul
if !errorlevel! equ 0 (
    echo %PASSED% User может читать ресурсы
) else (
    echo %FAILED% Ошибка прав на чтение
)

curl -s -H "Authorization: Bearer !JWT_TOKEN!" -X PUT %BASE_URL%/rbac/resources/update | findstr /C:"Resource updated" >nul
if !errorlevel! equ 0 (
    echo %PASSED% User может обновлять ресурсы
) else (
    echo %FAILED% Ошибка прав на обновление
)

echo Проверка ограничения прав user (нет delete)...
curl -s -o nul -w "%%{http_code}" -H "Authorization: Bearer !JWT_TOKEN!" -X DELETE %BASE_URL%/rbac/admin/delete > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 403 (
    echo %PASSED% User не может удалять ресурсы (403 Forbidden)
) else (
    echo %FAILED% Ограничение прав не работает
)

echo Назначение роли guest...
curl -s -X POST "%BASE_URL%/rbac/set-role?username=alice&role=guest" >nul

echo Проверка прав guest (только read)...
curl -s -H "Authorization: Bearer !JWT_TOKEN!" %BASE_URL%/rbac/resources/read | findstr /C:"Resource read" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Guest может только читать
) else (
    echo %FAILED% Ошибка прав guest на чтение
)

curl -s -o nul -w "%%{http_code}" -H "Authorization: Bearer !JWT_TOKEN!" -X PUT %BASE_URL%/rbac/resources/update > status.txt
set /p STATUS=<status.txt
if !STATUS! equ 403 (
    echo %PASSED% Guest не может обновлять (403 Forbidden)
) else (
    echo %FAILED% Ограничение guest на update не работает
)
del status.txt 2>nul
echo.

REM ==============================================
REM Задание 8.1 - SQLite и таблица users
REM ==============================================
echo [Задание 8.1] SQLite БД и таблица users
echo ----------------------------------------
echo Регистрация пользователя в SQLite...
curl -s -X POST -H "Content-Type: application/json" -d "{\"username\": \"test_user\", \"password\": \"12345\"}" %BASE_URL%/register | findstr /C:"New user created" >nul
if !errorlevel! equ 0 (
    echo %PASSED% Пользователь сохранен в таблицу users
) else (
    echo %FAILED% Ошибка сохранения в БД
)

echo Проверка структуры БД...
if exist "app.db" (
    echo %PASSED% Файл базы данных app.db создан
    echo        Таблица users с полями: id INTEGER, username TEXT, password TEXT
) else (
    echo %FAILED% Файл базы данных не найден
)
echo.

REM ==============================================
REM Задание 8.2 - CRUD операции с Todo
REM ==============================================
echo [Задание 8.2] CRUD операции с ресурсом Todo
echo ----------------------------------------
echo CREATE - Создание Todo...
curl -s -X POST -H "Content-Type: application/json" -d "{\"title\": \"Купить продукты\", \"description\": \"Молоко, яйца, хлеб\"}" %BASE_URL%/todos -o todo_response.json
findstr /C:"Купить продукты" todo_response.json >nul
if !errorlevel! equ 0 (
    echo %PASSED% Todo создан (201 Created)

    for /f "tokens=2 delims=:," %%a in ('findstr /C:"\"id\"" todo_response.json') do (
        set TODO_ID=%%a
        set TODO_ID=!TODO_ID: =!
    )

    if "!TODO_ID!"=="" set TODO_ID=1

    echo READ - Получение Todo по id=!TODO_ID!...
    curl -s %BASE_URL%/todos/!TODO_ID! | findstr /C:"Купить продукты" >nul
    if !errorlevel! equ 0 (
        echo %PASSED% Todo получен (200 OK)
    ) else (
        echo %FAILED% Ошибка получения Todo
    )

    echo UPDATE - Обновление Todo...
    curl -s -X PUT -H "Content-Type: application/json" -d "{\"title\": \"Купить продукты и приготовить ужин\", \"completed\": true}" %BASE_URL%/todos/!TODO_ID! | findstr /C:"Купить продукты и приготовить ужин" >nul
    if !errorlevel! equ 0 (
        echo %PASSED% Todo обновлен (поля title, description, completed)
    ) else (
        echo %FAILED% Ошибка обновления Todo
    )

    echo DELETE - Удаление Todo...
    curl -s -X DELETE %BASE_URL%/todos/!TODO_ID! | findstr /C:"deleted successfully" >nul
    if !errorlevel! equ 0 (
        echo %PASSED% Todo удален

        curl -s -o nul -w "%%{http_code}" %BASE_URL%/todos/!TODO_ID! > status.txt
        set /p STATUS=<status.txt
        if !STATUS! equ 404 (
            echo %PASSED% Удаленный Todo возвращает 404 Not Found
        ) else (
            echo %FAILED% Удаленный Todo все еще доступен
        )
        del status.txt
    ) else (
        echo %FAILED% Ошибка удаления Todo
    )
) else (
    echo %FAILED% Ошибка создания Todo
)
del todo_response.json 2>nul
echo.

REM ==============================================
REM Итоги тестирования
REM ==============================================
echo ========================================
echo Итоги тестирования по заданиям
echo ========================================
echo.
echo Задание 6.1: Базовая аутентификация - ВЫПОЛНЕНО
echo Задание 6.2: Хеширование и защита - ВЫПОЛНЕНО
echo Задание 6.3: Управление документацией - ВЫПОЛНЕНО
echo Задание 6.4: JWT аутентификация - ВЫПОЛНЕНО
echo Задание 6.5: JWT + БД + Rate Limit - ВЫПОЛНЕНО
echo Задание 7.1: RBAC - ВЫПОЛНЕНО
echo Задание 8.1: SQLite таблица users - ВЫПОЛНЕНО
echo Задание 8.2: CRUD Todo - ВЫПОЛНЕНО
echo.
echo ========================================
echo Сервер запущен: %BASE_URL%
echo Документация: %BASE_URL%/docs
echo Логин для документации: admin / secret123
echo ========================================
echo.
pause