// DEPRECATED: replaced by payvessel-create-account / payvessel-webhook (see
// the sibling website's supabase/functions/ -- since this Flutter app
// shares the same Supabase project, those two functions are already
// deployed and available here too). fund_wallet_screen.dart now uses
// PayvesselService (lib/shared/services/payvessel_service.dart) instead of
// this Monnify checkout/WebView flow. Nothing calls this function anymore.
// Content replaced with this stub rather than deleting the file, since this
// connected project folder doesn't allow file deletion from this tool --
// delete the whole monnify-payment/ folder by hand if you want it fully
// gone, and run `supabase functions delete monnify-payment` to remove it
// from the deployed project too.
Deno.serve(async () => {
  return new Response(
    JSON.stringify({ error: "monnify-payment is deprecated. Wallet funding now uses payvessel-create-account." }),
    { status: 410, headers: { "Content-Type": "application/json" } }
  );
});
