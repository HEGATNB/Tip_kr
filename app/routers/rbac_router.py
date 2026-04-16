# Задание 7.1 - RBAC реализация
from fastapi import APIRouter, Depends, HTTPException, status
from app.dependencies import check_permission, user_roles
from app.auth import get_current_user  # Добавлен импорт

router = APIRouter(prefix="/rbac", tags=["rbac"])

# Установка роли для тестирования
@router.post("/set-role")
def set_role(username: str, role: str):
    if role not in ["admin", "user", "guest"]:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid role. Must be admin, user, or guest"
        )
    user_roles[username] = role
    return {"message": f"Role '{role}' set for user '{username}'"}

# Ресурсы для разных ролей
@router.post("/admin/create")
def admin_create(username: str = Depends(check_permission("create"))):
    return {"message": f"Resource created by admin {username}"}

@router.get("/resources/read")
def read_resource(username: str = Depends(check_permission("read"))):
    return {"message": f"Resource read by {username}"}

@router.put("/resources/update")
def update_resource(username: str = Depends(check_permission("update"))):
    return {"message": f"Resource updated by {username}"}

@router.delete("/admin/delete")
def delete_resource(username: str = Depends(check_permission("delete"))):
    return {"message": f"Resource deleted by admin {username}"}

# Защищенный ресурс из задания 7.1
@router.get("/protected_resource")
def protected_rbac_resource(username: str = Depends(get_current_user)):
    role = user_roles.get(username, "guest")
    return {
        "message": f"Access granted to protected resource",
        "user": username,
        "role": role
    }