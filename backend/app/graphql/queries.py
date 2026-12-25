import datetime as dt

import strawberry
from strawberry.types import Info

from app.config import settings
from app.graphql import types as T
from app.graphql.context import IsAuthenticated
from app.services import booking_service
from app.services.errors import AppError


@strawberry.type
class Query:
    # ----- publik (boleh diakses tamu) -----
    @strawberry.field
    def floors(self, info: Info) -> list[T.FloorType]:
        return [T.to_floor(f) for f in booking_service.list_floors(info.context.db)]

    @strawberry.field
    def floor(self, info: Info, id: int) -> T.FloorType | None:
        f = booking_service.get_floor(info.context.db, id)
        return T.to_floor(f) if f else None

    @strawberry.field
    def tables(self, info: Info, floor_id: int | None = None) -> list[T.TableType]:
        return [T.to_table(t) for t in booking_service.list_tables(info.context.db, floor_id)]

    @strawberry.field
    def table(self, info: Info, id: int) -> T.TableType | None:
        t = booking_service.get_table(info.context.db, id)
        return T.to_table(t) if t else None

    @strawberry.field
    def availability(self, info: Info, table_id: int, date: dt.date) -> list[T.SlotType]:
        slots = booking_service.get_availability(info.context.db, table_id, date)
        return [T.SlotType(**s) for s in slots]

    @strawberry.field
    def booking_rules(self) -> T.BookingRulesType:
        return T.BookingRulesType(open_hour=settings.open_hour, close_hour=settings.close_hour,
                                  max_duration_hours=settings.max_duration_hours,
                                  hold_minutes=settings.booking_hold_minutes,
                                  max_days_ahead=settings.max_days_ahead)

    @strawberry.field
    def payment_config(self) -> T.PaymentConfigType:
        # Client key Midtrans memang publik; Server Key TIDAK pernah dikirim ke client.
        client_key = (settings.midtrans_client_key or "").strip(" \"'\t\r\n")
        return T.PaymentConfigType(client_key=client_key,
                                   is_production=settings.midtrans_is_production)

    # ----- butuh login -----
    @strawberry.field(permission_classes=[IsAuthenticated])
    def me(self, info: Info) -> T.UserType:
        return T.to_user(info.context.user)

    @strawberry.field(permission_classes=[IsAuthenticated])
    def my_bookings(self, info: Info) -> list[T.BookingType]:
        ctx = info.context
        return [T.to_booking(b) for b in booking_service.list_my_bookings(ctx.db, ctx.user)]

    @strawberry.field(permission_classes=[IsAuthenticated])
    def booking(self, info: Info, id: int) -> T.BookingType:
        ctx = info.context
        return T.to_booking(booking_service.get_my_booking(ctx.db, ctx.user, id))
