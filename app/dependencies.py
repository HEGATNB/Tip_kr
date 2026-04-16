# Задание 7.1 - RBAC роли и разрешения
from typing import List, Dict
from fastapi import HTTPException, status, Depends
from app.auth import get_current_user

roles_permissions: Dict[str, List[str]] = {
    "admin": ["create", "read", "update", "delete"],
    "user": ["read", "update"],
    "guest": ["read"]
}

user_roles: Dict[str, str] = {}


def check_permission(required_permission: str):
    def permission_checker(username: str = Depends(get_current_user)):
        role = user_roles.get(username, "guest")
        permissions = roles_permissions.get(role, [])

        if required_permission not in permissions:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Insufficient permissions. Required: {required_permission}"
            )
        return username

    return permission_checker