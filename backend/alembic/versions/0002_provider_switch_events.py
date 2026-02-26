"""provider switch events

Revision ID: 0002_provider_switch_events
Revises: 0001_initial
Create Date: 2026-02-26 00:15:00
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0002_provider_switch_events"
down_revision: str | None = "0001_initial"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "providerswitchevent",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("provider_name", sa.String(length=40), nullable=False),
        sa.Column("reason", sa.String(length=160), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_providerswitchevent_provider_name",
        "providerswitchevent",
        ["provider_name"],
        unique=False,
    )
    op.create_index(
        "ix_providerswitchevent_status",
        "providerswitchevent",
        ["status"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_providerswitchevent_status", table_name="providerswitchevent")
    op.drop_index("ix_providerswitchevent_provider_name", table_name="providerswitchevent")
    op.drop_table("providerswitchevent")
