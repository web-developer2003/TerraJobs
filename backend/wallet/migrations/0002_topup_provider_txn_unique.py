# Conditional uniqueness for provider transaction ids (overhaul Task 18):
# one provider transaction can confirm at most one top-up; blank ids
# (still-pending top-ups) are exempt from the constraint.
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("wallet", "0001_initial"),
    ]

    operations = [
        migrations.AddConstraint(
            model_name="topup",
            constraint=models.UniqueConstraint(
                condition=models.Q(("provider_transaction_id", ""), _negated=True),
                fields=("provider", "provider_transaction_id"),
                name="topup_unique_provider_txn",
            ),
        ),
    ]
