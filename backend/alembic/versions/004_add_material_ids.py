"""Add material_ids column to lesson_plans

Revision ID: 004_add_material_ids
Revises: 003_add_raw_json
Create Date: 2026-03-19 16:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = "004_add_material_ids"
down_revision: Union[str, None] = "003_add_raw_json"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column("lesson_plans", sa.Column("material_ids", sa.JSON(), nullable=True))


def downgrade() -> None:
    op.drop_column("lesson_plans", "material_ids")
