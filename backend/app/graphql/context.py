from fastapi import Depends, Request
from sqlalchemy.orm import Session
from strawberry.fastapi import BaseContext
from strawberry.permission import BasePermission
from strawberry.types import Info

from app.database import get_db
from app.models import User
from app.services.auth_service import decode_access_token


class Context(BaseContext):
    def __init__(self, db: Session, user: User | None):
        super().__init__()
        self.db = db
        self.user = user


def get_context(request: Request, db: Session = Depends(get_db)) -> Context:
    """Dibuat untuk setiap request GraphQL: membuka session DB dan membaca header Authorization: Bearer <JWT>."""
    user = None
    header = request.headers.get("authorization", "")
    if header.lower().startswith("bearer "):
        user_id = decode_access_token(header[7:].strip())
        if user_id is not None:
            candidate = db.get(User, user_id)
            if candidate is not None and candidate.is_active:
                user = candidate
    return Context(db=db, user=user)


class IsAuthenticated(BasePermission):
    message = "Silakan login terlebih dahulu."

    def has_permission(self, source, info: Info, **kwargs) -> bool:
        return info.context.user is not None
