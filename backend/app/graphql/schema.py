import logging

import strawberry
from graphql import GraphQLError
from strawberry.extensions import MaskErrors, QueryDepthLimiter

from app.graphql.mutations import Mutation
from app.graphql.queries import Query
from app.services.errors import AppError

logger = logging.getLogger("app.graphql")


class _HideExpectedErrors(logging.Filter):
    """Pesan seperti 'password salah' atau 'jadwal bentrok' adalah hal normal, bukan error server,
    jadi tidak perlu mencetak traceback panjang di log. Error tak terduga tetap tercatat."""

    def filter(self, record: logging.LogRecord) -> bool:
        exc = record.exc_info[1] if record.exc_info else None
        original = getattr(exc, "original_error", None) or exc
        return not isinstance(original, (AppError, GraphQLError))


logging.getLogger("strawberry.execution").addFilter(_HideExpectedErrors())


def _should_mask(error: GraphQLError) -> bool:
    """Pesan AppError, izin (login), dan validasi GraphQL ditampilkan; error tak terduga disamarkan agar tidak bocor detail."""
    original = error.original_error
    if original is None or isinstance(original, (AppError, GraphQLError)):
        return False
    logger.exception("Error tak terduga di GraphQL", exc_info=original)
    return True


schema = strawberry.Schema(
    query=Query,
    mutation=Mutation,
    extensions=[MaskErrors(should_mask_error=_should_mask), QueryDepthLimiter(max_depth=8)],
)
