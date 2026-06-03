from django.urls import path

from .views import (
    LedgerListView,
    MyWalletView,
    TopUpCreateView,
    topup_callback,
)

urlpatterns = [
    path("wallet/", MyWalletView.as_view(), name="my-wallet"),
    path("wallet/ledger/", LedgerListView.as_view(), name="wallet-ledger"),
    path("wallet/topup/", TopUpCreateView.as_view(), name="wallet-topup"),
    path("wallet/topup/callback/<str:provider>/", topup_callback,
         name="wallet-topup-callback"),
]
