from decimal import Decimal

from django.contrib import admin, messages
from django.shortcuts import redirect, render
from django.urls import path
from django.utils import timezone
from django import forms

from . import services as wallet_services
from .models import LedgerEntry, TopUp, Wallet


class LedgerEntryInline(admin.TabularInline):
    model = LedgerEntry
    extra = 0
    can_delete = False
    readonly_fields = (
        "entry_type", "amount", "available_after", "reserved_after",
        "job", "reference", "note", "created_at",
    )

    def has_add_permission(self, request, obj=None):
        return False


class AddFundsForm(forms.Form):
    amount = forms.DecimalField(
        min_value=Decimal("0.01"),
        max_digits=14,
        decimal_places=2,
        help_text="Amount in UZS to credit to this wallet.",
    )
    note = forms.CharField(
        max_length=255, required=False,
        help_text="Optional note for the ledger entry (e.g. 'Demo seed').",
    )


@admin.register(Wallet)
class WalletAdmin(admin.ModelAdmin):
    list_display = ("user", "available", "reserved", "total", "currency", "add_funds_link")
    search_fields = ("user__phone", "user__username")
    readonly_fields = ("available", "reserved", "created_at", "updated_at")
    inlines = [LedgerEntryInline]

    @admin.display(description="total")
    def total(self, obj):
        return obj.total

    @admin.display(description="actions")
    def add_funds_link(self, obj):
        from django.utils.html import format_html
        return format_html(
            '<a class="button" href="{}">+ Add funds</a>',
            f"./{obj.pk}/add-funds/",
        )

    def get_urls(self):
        return [
            path(
                "<int:wallet_id>/add-funds/",
                self.admin_site.admin_view(self.add_funds_view),
                name="wallet_wallet_add_funds",
            ),
        ] + super().get_urls()

    def add_funds_view(self, request, wallet_id):
        wallet = Wallet.objects.get(pk=wallet_id)

        if request.method == "POST":
            form = AddFundsForm(request.POST)
            if form.is_valid():
                amount = form.cleaned_data["amount"]
                note = form.cleaned_data["note"] or "Manual admin top-up"

                # 1. Record the TopUp as a paid manual transaction (audit trail).
                topup = TopUp.objects.create(
                    wallet=wallet,
                    amount=amount,
                    provider=TopUp.Provider.MANUAL,
                    status=TopUp.Status.PAID,
                    paid_at=timezone.now(),
                )

                # 2. Credit the wallet through the ledger (the part that was missing).
                wallet_services.top_up(
                    wallet, amount,
                    reference=f"manual-topup-{topup.pk}",
                    note=note,
                    created_by=request.user,
                )

                messages.success(
                    request,
                    f"Added {amount} UZS to {wallet.user}. Wallet balance updated.",
                )
                return redirect("admin:wallet_wallet_change", wallet_id)
        else:
            form = AddFundsForm()

        return render(request, "admin/wallet/add_funds.html", {
            "form": form,
            "wallet": wallet,
            "title": f"Add funds to {wallet.user}",
            "opts": self.model._meta,
            "has_view_permission": True,
        })


@admin.register(LedgerEntry)
class LedgerEntryAdmin(admin.ModelAdmin):
    list_display = (
        "created_at", "wallet", "entry_type", "amount",
        "available_after", "reserved_after", "job",
    )
    list_filter = ("entry_type",)
    search_fields = ("wallet__user__phone", "reference")
    readonly_fields = [f.name for f in LedgerEntry._meta.fields]

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False  # ledger is immutable


@admin.register(TopUp)
class TopUpAdmin(admin.ModelAdmin):
    list_display = (
        "created_at", "wallet", "amount", "provider", "status", "paid_at",
    )
    list_filter = ("provider", "status")
    search_fields = ("wallet__user__phone", "provider_transaction_id")

    def save_model(self, request, obj, form, change):
        """When an admin sets a TopUp's status to PAID, credit the wallet
        via the ledger service. This is the canonical path for manual top-ups.
        Uses the TopUp pk as the idempotency reference so re-saves are safe.
        """
        was_paid_before = False
        if change:
            old = TopUp.objects.filter(pk=obj.pk).first()
            was_paid_before = bool(old and old.status == TopUp.Status.PAID)

        is_paid_now = obj.status == TopUp.Status.PAID
        will_credit = is_paid_now and not was_paid_before

        if will_credit and obj.paid_at is None:
            obj.paid_at = timezone.now()

        super().save_model(request, obj, form, change)

        if will_credit:
            wallet_services.top_up(
                obj.wallet, obj.amount,
                reference=f"manual-topup-{obj.pk}",
                note=f"Top-up via admin (provider={obj.provider})",
                created_by=request.user,
            )
            messages.success(
                request,
                f"Credited {obj.amount} UZS to {obj.wallet.user}.",
            )
