"""initial schema

Revision ID: 0001_initial
Revises:
Create Date: 2026-02-26 00:00:00
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "0001_initial"
down_revision: str | None = None
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "profile",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("name", sa.String(length=80), nullable=False),
        sa.Column("avatar", sa.String(length=8), nullable=False),
        sa.Column("parent_pin_hash", sa.String(length=128), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_profile_name", "profile", ["name"], unique=False)

    op.create_table(
        "attempt",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("profile_id", sa.String(), nullable=False),
        sa.Column("activity_type", sa.String(length=50), nullable=False),
        sa.Column("skill", sa.String(length=50), nullable=False),
        sa.Column("correct", sa.Boolean(), nullable=False),
        sa.Column("response_time_ms", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["profile_id"], ["profile.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_attempt_profile_id", "attempt", ["profile_id"], unique=False)
    op.create_index("ix_attempt_skill", "attempt", ["skill"], unique=False)

    op.create_table(
        "masterystate",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("profile_id", sa.String(), nullable=False),
        sa.Column("skill", sa.String(length=50), nullable=False),
        sa.Column("probability", sa.Float(), nullable=False),
        sa.Column("attempts_count", sa.Integer(), nullable=False),
        sa.Column("last_updated_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["profile_id"], ["profile.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("profile_id", "skill", name="uq_profile_skill"),
    )
    op.create_index("ix_masterystate_profile_id", "masterystate", ["profile_id"], unique=False)
    op.create_index("ix_masterystate_skill", "masterystate", ["skill"], unique=False)

    op.create_table(
        "rewardledger",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("profile_id", sa.String(), nullable=False),
        sa.Column("reward_type", sa.String(length=32), nullable=False),
        sa.Column("reward_code", sa.String(length=64), nullable=False),
        sa.Column("amount", sa.Integer(), nullable=False),
        sa.Column("metadata_json", sa.String(length=1024), nullable=False),
        sa.Column("created_at", sa.DateTime(), nullable=False),
        sa.ForeignKeyConstraint(["profile_id"], ["profile.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_rewardledger_profile_id", "rewardledger", ["profile_id"], unique=False)
    op.create_index("ix_rewardledger_reward_code", "rewardledger", ["reward_code"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_rewardledger_reward_code", table_name="rewardledger")
    op.drop_index("ix_rewardledger_profile_id", table_name="rewardledger")
    op.drop_table("rewardledger")

    op.drop_index("ix_masterystate_skill", table_name="masterystate")
    op.drop_index("ix_masterystate_profile_id", table_name="masterystate")
    op.drop_table("masterystate")

    op.drop_index("ix_attempt_skill", table_name="attempt")
    op.drop_index("ix_attempt_profile_id", table_name="attempt")
    op.drop_table("attempt")

    op.drop_index("ix_profile_name", table_name="profile")
    op.drop_table("profile")
