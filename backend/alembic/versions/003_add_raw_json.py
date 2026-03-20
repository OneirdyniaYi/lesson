"""Add raw_json column to materials

Revision ID: 003_add_raw_json
Revises: 002_media_assets
Create Date: 2026-03-19 12:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = "003_add_raw_json"
down_revision: Union[str, None] = "002_media_assets"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("materials", sa.Column("raw_json", sa.JSON(), nullable=True))


def downgrade() -> None:
    op.drop_column("materials", "raw_json")
