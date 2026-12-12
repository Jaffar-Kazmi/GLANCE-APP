"""stored_blobs table for database image storage

Encrypted photos/heatmaps can live in Postgres (STORAGE_BACKEND=database) on
hosts without a persistent disk.

Revision ID: b7d2e4c1f9a3
Revises: a3c9f1b27e10
Create Date: 2026-12-11 19:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'b7d2e4c1f9a3'
down_revision: Union[str, None] = 'a3c9f1b27e10'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'stored_blobs',
        sa.Column('blob_key', sa.String(length=255), nullable=False),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint('blob_key'),
    )


def downgrade() -> None:
    op.drop_table('stored_blobs')
