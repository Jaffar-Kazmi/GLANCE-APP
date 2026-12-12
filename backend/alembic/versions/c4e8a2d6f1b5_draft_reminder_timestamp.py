"""clinicians.last_draft_reminder_at for the daily unfinished-screening reminder

Revision ID: c4e8a2d6f1b5
Revises: b7d2e4c1f9a3
Create Date: 2026-12-12 00:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'c4e8a2d6f1b5'
down_revision: Union[str, None] = 'b7d2e4c1f9a3'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('clinicians', sa.Column('last_draft_reminder_at', sa.DateTime(timezone=True), nullable=True))


def downgrade() -> None:
    op.drop_column('clinicians', 'last_draft_reminder_at')
