#!/usr/bin/env bash
# DEPRECATED: this patch script wired in Xpress Wallet as a wallet-funding
# provider, but that integration was never finished/verified and nothing in
# the app calls it -- Monnify is the real, working funding provider (see
# supabase/functions/monnify-payment/). Left as a no-op stub rather than
# deleted, since this connected project folder doesn't allow file deletion
# from this tool. Safe to delete this file by hand.
echo "apply-xpresswallet.sh is deprecated and does nothing. Wallet funding uses Monnify -- see supabase/functions/monnify-payment/."
exit 0
