"""clinician contact details and notification preferences

Adds the profile fields behind FR-1.17 (phone, designation, institution) and the
draft-reminder toggle behind FR-1.18 (push_enabled already covers completion alerts).

Revision ID: a3c9f1b27e10
Revises: d5e4ed352671
Create Date: 2026-12-11 09:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'a3c9f1b27e10'
down_revision: Union[str, None] = 'd5e4ed352671'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('clinicians', sa.Column('phone', sa.String(length=30), nullable=True))
    op.add_column('clinicians', sa.Column('designation', sa.String(length=120), nullable=True))
    op.add_column('clinicians', sa.Column('institution', sa.String(length=160), nullable=True))
    op.add_column(
        'clinicians',
        sa.Column('draft_reminders_enabled', sa.Boolean(), server_default=sa.text('true'), nullable=False),
    )


def downgrade() -> None:
    op.drop_column('clinicians', 'draft_reminders_enabled')
    op.drop_column('clinicians', 'institution')
    op.drop_column('clinicians', 'designation')
    op.drop_column('clinicians', 'phone')
