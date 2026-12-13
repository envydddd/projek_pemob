import logging

import strawberry
from graphql import GraphQLError
from strawberry.extensions import MaskErrors, QueryDepthLimiter

from app.graphql.mutations import Mutation
from app.graphql.queries import Query
from app.services.errors import AppError

logger = logging.getLogger("app.graphql")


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
